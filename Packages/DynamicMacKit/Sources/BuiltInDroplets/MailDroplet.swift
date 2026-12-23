import AppKit
import CoreKit
import DesignSystem
import DropletKit
import Observation
import SwiftUI

public typealias MailSettings = PreferenceStore<MailPreferences>

public nonisolated struct MailPreferences: Preferences {
    var minutes = 2
    var usesMailApp = true
    /// Accounts the user signed in to here. Their keys are in the Keychain.
    var connected: [MailAccount] = []
    /// What the card shows: everything, the Mail app, or one account.
    var source = MailDroplet.everything
    var hiddenAccounts: Set<String> = []
    var showsNotices = true
    var showsSubjects = true
    var showsBesideNotch = false

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case minutes = "mailMinutes"
        case usesMailApp = "mailUseApp"
        case connected = "mailConnected"
        case source = "mailSource"
        case hiddenAccounts = "mailHidden"
        case showsNotices = "mailNotices"
        case showsSubjects = "mailSubjects"
        case showsBesideNotch = "mailBesideNotch"
    }
}

/// Unread mail from the accounts in the Mail app, and from Gmail and Outlook accounts the user signed in to here.
@Observable
public final class MailDroplet: Droplet {
    public let info = DropletInfo(
        id: "mail", name: "Mail", symbol: "envelope.fill",
        summary: "Unread messages from Gmail, Outlook and Apple Mail.",
        placement: .widget, startsWide: true)

    nonisolated struct Message: Identifiable, Equatable {
        /// The Message-ID header, so the same message from two sources counts once.
        let id: String
        let subject: String
        let sender: String
        let date: Date
        let account: String
        /// The message on the provider's website.
        var page: URL?

        /// Opens the message where it came from.
        var url: URL? {
            if let page { return page }
            var allowed = CharacterSet.alphanumerics
            allowed.insert(charactersIn: "-._~")
            return "<\(id)>".addingPercentEncoding(withAllowedCharacters: allowed).flatMap {
                URL(string: "message://\($0)")
            }
        }

        /// "Ada Lovelace <ada@example.com>" becomes "Ada Lovelace".
        var name: String {
            let name = sender.prefix { $0 != "<" }.trimmingCharacters(in: .whitespaces.union(["\""]))
            return name.isEmpty ? sender : name
        }
    }

    struct Inbox {
        var unread = 0
        var messages: [Message] = []
        /// Everything seen before, or `nil` before the first look.
        var known: Set<String>?
        var checkedAt: Date?
        var problem: MailError?
    }

    nonisolated static let everything = "all"
    nonisolated static let mailApp = "mail"
    static let bundleID = "com.apple.mail"
    static var isAvailable: Bool { Automation.permittedApps.contains(bundleID) }

    public let settings: MailSettings
    private(set) var access: Automation.Access?
    /// By `mailApp` or the id of an account.
    private(set) var inboxes: [String: Inbox] = [:]
    /// The accounts in the Mail app.
    private(set) var accounts: [String] = []
    private(set) var isSigningIn = false
    private(set) var signInProblem: String?
    /// Mail was open and allowed, but did not answer the last time.
    private(set) var didFail = false
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var isChecking = false
    @ObservationIgnored private var tokens: [String: MailTokens] = [:]
    @ObservationIgnored private let vault: any TokenVault
    @ObservationIgnored private let load: MailClient.Load
    @ObservationIgnored private let present: (IslandNotice) -> Void

    public convenience init(defaults: UserDefaults, present: @escaping (IslandNotice) -> Void) {
        self.init(defaults: defaults, vault: Keychain(), load: MailClient.online, present: present)
    }

    init(
        defaults: UserDefaults, vault: any TokenVault, load: @escaping MailClient.Load,
        present: @escaping (IslandNotice) -> Void
    ) {
        settings = MailSettings(defaults: defaults)
        self.vault = vault
        self.load = load
        self.present = present
    }

    /// The companies this app talks to over the internet.
    public var onlineServices: [String] {
        Set(settings.connected.map { $0.provider == .gmail ? "Google" : "Microsoft" }).sorted()
    }

    /// The sources that are in use, by id and name.
    var sources: [(id: String, name: String)] {
        (Self.isAvailable && settings.usesMailApp ? [(Self.mailApp, "Apple Mail")] : [])
            + settings.connected.map { ($0.id, $0.address) }
    }

    /// The source on the card. One that is gone gives way to all of them.
    var source: String { sources.contains { $0.id == settings.source } ? settings.source : Self.everything }

    private var shown: [Inbox] {
        guard source == Self.everything else { return inboxes[source].map { [$0] } ?? [] }
        let ids = (settings.usesMailApp ? [Self.mailApp] : []) + settings.connected.map(\.id)
        return ids.compactMap { inboxes[$0] }
    }

    var unread: Int { shown.reduce(0) { $0 + $1.unread } }

    var messages: [Message] {
        var seen: Set<String> = []
        return shown.flatMap(\.messages).filter { seen.insert($0.id).inserted }.sorted { $0.date > $1.date }
    }

    /// Whether at least one source on the card could be read.
    var isReady: Bool { shown.contains { $0.checkedAt != nil } }

    /// The account on the card that must be signed in to again.
    var signedOut: MailAccount? {
        settings.connected.first {
            inboxes[$0.id]?.problem == .signedOut && [Self.everything, $0.id].contains(source)
        }
    }

    public var status: CompactStatus? {
        guard settings.showsBesideNotch, unread > 0 else { return nil }
        return CompactStatus(symbol: "envelope.fill", text: "\(unread)", tint: .blue)
    }

    public func start() {
        guard task == nil else { return }
        let account = MailAccount(provider: .gmail, address: "ada@example.com")
        settings.connected = [account, MailAccount(provider: .outlook, address: "ada@example.org")]
        update(
            account.id, total: 12,
            found: ["Grace Hopper", "Alan Kay", "Mary Shaw"].enumerated().map {
                Message(
                    id: $1, subject: "Notes from the last meeting", sender: $1, date: .now - Double($0 * 4000 + 300),
                    account: account.address, page: account.page)
            })
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds((self?.settings.minutes ?? 2) * 60))
            }
        }
    }

    public func stop() {
        task?.cancel()
        task = nil
        (inboxes, tokens, didFail) = ([:], [:], false)
    }

    public func setAwake(_ isAwake: Bool) {
        if isAwake {
            start()
        } else {
            task?.cancel()
            task = nil
        }
    }

    public func makeView() -> AnyView { AnyView(MailWidget(info: info, droplet: self)) }

    func connect() async {
        access = await Automation.access(to: Self.bundleID, asking: true)
        await refresh()
    }

    /// The accounts stay, because the user added them.
    public func resetSettings() {
        var values = MailPreferences()
        values.connected = settings.connected
        settings.values = values
    }

    /// - Parameter age: Accounts that were checked more recently than this are left alone.
    func refresh(olderThan age: TimeInterval = 0) async {
        guard task != nil else { return }
        if Self.isAvailable, settings.usesMailApp { await refreshMailApp() } else { inboxes[Self.mailApp] = nil }
        await refreshAccounts(olderThan: age)
    }

    private func refreshMailApp() async {
        guard Automation.isRunning(Self.bundleID) else {
            access = .notRunning
            return
        }
        access = await Automation.access(to: Self.bundleID, asking: false)
        guard access == .granted else { return }
        let result = await Automation.run(Self.script, in: Self.bundleID)?.items ?? []
        // It may have been turned off while Mail was thinking.
        guard task != nil, settings.usesMailApp else { return }
        didFail = result.count != 3
        guard !didFail else { return }
        accounts = result[1].items.compactMap(\.stringValue)
        update(total: result[0].intValue, found: result[2].items.compactMap(Self.message))
    }

    // MARK: Accounts

    /// Opens the provider's own page in a browser window. DynamicMac never sees the password.
    func signIn(to provider: MailProvider, _ signIn: MailSignIn = MailSignIn()) async {
        guard !isSigningIn else { return }
        (isSigningIn, signInProblem) = (true, nil)
        defer { isSigningIn = false }
        do {
            let client = MailClient(provider: provider, load: load)
            let new = try await signIn.run(client)
            let account = MailAccount(provider: provider, address: try await client.address(new))
            guard let key = new.refresh, await vault.save(key, for: account.id) else { throw MailError.notSaved }
            tokens[account.id] = new
            inboxes[account.id] = nil
            if !settings.connected.contains(account) { settings.connected.append(account) }
            await refreshAccounts()
        } catch {
            let problem = error as? MailError ?? .offline
            if problem != .cancelled { signInProblem = problem.text(provider.name) }
        }
    }

    func signOut(of account: MailAccount) async {
        settings.connected.removeAll { $0 == account }
        (inboxes[account.id], tokens[account.id]) = (nil, nil)
        let key = await vault.read(account.id)
        await vault.remove(account.id)
        if let key { await MailClient(provider: account.provider, load: load).revoke(key) }
    }

    private func refreshAccounts(olderThan age: TimeInterval = 0) async {
        if task != nil { return }
        guard !isChecking else { return }
        isChecking = true
        defer { isChecking = false }
        for account in settings.connected {
            if let last = inboxes[account.id]?.checkedAt, -last.timeIntervalSinceNow < age { continue }
            do {
                let client = MailClient(provider: account.provider, load: load)
                let token = try await token(for: account, client)
                let found = try await client.inbox(token, of: account, known: inboxes[account.id]?.messages ?? [])
                // It may have been signed out while the answer was on its way.
                guard task != nil, settings.connected.contains(account) else { continue }
                update(account.id, total: found.unread, found: found.messages)
            } catch {
                guard task != nil, settings.connected.contains(account) else { continue }
                let problem = error as? MailError ?? .offline
                // The next look asks for a new pass.
                if problem == .refused(401) { tokens[account.id] = nil }
                inboxes[account.id, default: Inbox()].problem = problem
            }
        }
    }

    private func token(for account: MailAccount, _ client: MailClient) async throws -> MailTokens {
        if let saved = tokens[account.id], saved.expires > .now { return saved }
        guard let key = await vault.read(account.id) else { throw MailError.signedOut }
        let new = try await client.renew(key)
        // Signing out has deleted the key, so it must not come back.
        guard settings.connected.contains(account) else { throw MailError.cancelled }
        // Microsoft gives a new key with each renewal.
        if let next = new.refresh, next != key { _ = await vault.save(next, for: account.id) }
        tokens[account.id] = new
        return new
    }

    /// Announces messages that arrived since the last look, but nothing on the first one.
    func update(_ source: String = MailDroplet.mailApp, total: Int, found: [Message]) {
        let hidden = source == Self.mailApp ? settings.hiddenAccounts : []
        let visible = found.filter { !hidden.contains($0.account) }.sorted { $0.date > $1.date }
        let isFirst = inboxes[source]?.known == nil
        let known = inboxes.values.reduce(into: Set<String>()) { $0.formUnion($1.known ?? []) }
        // Mail counts all accounts together, so with a filter only the messages listed here count.
        inboxes[source] = Inbox(
            unread: hidden.isEmpty ? total : visible.count, messages: visible,
            known: (inboxes[source]?.known ?? []).union(found.map(\.id)), checkedAt: .now)
        let new = isFirst ? [] : visible.filter { !known.contains($0.id) }
        guard settings.showsNotices, let first = new.first else { return }
        let title = new.count > 1 ? "\(new.count) new messages" : first.name
        let detail = settings.showsSubjects && new.count == 1 ? first.subject : "New mail"
        present(
            IslandNotice(duration: .seconds(5), priority: .normal) {
                AnyView(MailNotice(title: title, detail: detail, open: { self.open(new.count == 1 ? first.url : nil) }))
            })
    }

    /// Opens a message, or the inbox of what the card shows.
    func open(_ url: URL? = nil) {
        if let url {
            NSWorkspace.shared.open(url)
        } else if let account = settings.connected.first(where: { $0.id == source })
            ?? (settings.usesMailApp ? nil : settings.connected.first)
        {
            NSWorkspace.shared.open(account.page)
        } else {
            Automation.launch(Self.bundleID)
        }
    }

    private static func message(_ row: ScriptValue) -> Message? {
        let values = row.items
        guard values.count == 5, let id = values[0].stringValue, !id.isEmpty else { return nil }
        return Message(
            id: id, subject: values[1].stringValue ?? "", sender: values[2].stringValue ?? "",
            date: values[3].dateValue ?? .distantPast, account: values[4].stringValue ?? "")
    }

    /// Looks only at the newest messages, so a large inbox stays fast. Never reads the text of a message.
    private static let script = """
        set messageCount to count messages of inbox
        if messageCount > 25 then set messageCount to 25
        set foundMessages to {}
        if messageCount > 0 then
            set {messageIDs, messageSubjects, messageSenders, messageDates, messageStates} to ¬
                {message id, subject, sender, date received, read status} of messages 1 thru messageCount of inbox
            repeat with i from 1 to messageCount
                if not (item i of messageStates) then
                    set accountName to ""
                    try
                        set accountName to name of account of mailbox of message i of inbox
                    end try
                    set end of foundMessages to {item i of messageIDs, item i of messageSubjects, ¬
                        item i of messageSenders, item i of messageDates, accountName}
                    if (count foundMessages) is 10 then exit repeat
                end if
            end repeat
        end if
        return {unread count of inbox, name of every account, foundMessages}
        """
}
