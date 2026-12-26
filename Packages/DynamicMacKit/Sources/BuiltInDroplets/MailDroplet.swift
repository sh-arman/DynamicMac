import AppKit
import CoreKit
import DesignSystem
import DropletKit
import Observation
import SwiftUI

public typealias MailSettings = PreferenceStore<MailPreferences>

public nonisolated struct MailPreferences: Preferences {
    var minutes = 2
    /// Whether the Mail app is connected.
    var usesMailApp = false
    /// What the card shows: everything, the Mail app, or one account.
    var source = MailDroplet.everything
    /// Accounts in the Mail app.
    var hiddenAccounts: Set<String> = []
    /// Accounts signed in to here that are only used for the calendar.
    var hiddenOnline: Set<String> = []
    /// Accounts whose new mail is not announced.
    var mutedAccounts: Set<String> = []
    var showsSubjects = true
    /// The first words of a message. Only the Mail app gives them.
    var showsPreviews = true
    var showsBesideNotch = false

    public init() {}

    /// A reset leaves the connection alone.
    public var restored: Self {
        var result = Self()
        result.usesMailApp = usesMailApp
        return result
    }

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case minutes = "mailMinutes"
        case usesMailApp = "mailUseApp"
        case source = "mailSource"
        case hiddenAccounts = "mailHidden"
        case hiddenOnline = "mailHiddenOnline"
        case mutedAccounts = "mailMuted"
        case showsSubjects = "mailSubjects"
        case showsPreviews = "mailPreviews"
        case showsBesideNotch = "mailBesideNotch"
    }
}

/// Unread mail from the accounts in the Mail app, and from Gmail and Outlook accounts the user signed in to here.
@Observable
public final class MailDroplet: Droplet {
    public let info = DropletInfo(
        id: "mail", name: "Mail", symbol: "envelope.fill",
        summary: "Your mail from Gmail, Outlook and Apple Mail.",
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
        var isUnread = true
        /// What Gmail and the sender in Outlook call important, and what is flagged in the Mail app.
        var isImportant = false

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
        /// What the source said, before accounts were left out.
        var total = 0
        /// The newest ones, and those before them that are unread.
        var messages: [Message] = []
        /// Everything seen before, or `nil` before the first look.
        var known: Set<String>?
        var checkedAt: Date?
        var problem: OnlineError?
    }

    /// What came before the newest messages, a page at a time while someone scrolls.
    private struct Older {
        var messages: [Message] = []
        /// Where the next page starts.
        var cursor: String?
        var hasEnded = false
    }

    nonisolated static let page = 25
    nonisolated static let everything = "all"
    nonisolated static let mailApp = "mail"
    static let bundleID = "com.apple.mail"
    static var isAvailable: Bool { Automation.permittedApps.contains(bundleID) }

    public let settings: MailSettings
    let online: OnlineAccounts
    private(set) var access: Automation.Access?
    /// By `mailApp` or the id of an account.
    private(set) var inboxes: [String: Inbox] = [:]
    private var older: [String: Older] = [:]
    /// Counts the pages, also those that could not be read.
    private(set) var pagesRead = 0
    @ObservationIgnored private var isPaging = false
    /// The first words of messages, by id. Kept in memory only.
    var previews: [String: String] = [:]
    /// The accounts in the Mail app.
    private(set) var accounts: [String] = []
    /// Mail was open and allowed, but did not answer the last time.
    private(set) var didFail = false
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Runs while the user reads in Mail.
    @ObservationIgnored private var readTask: Task<Void, Never>?
    @ObservationIgnored private var isChecking = false
    @ObservationIgnored private var readUntil = Date.distantPast
    /// How many cards are on the screen.
    @ObservationIgnored private var watchers = 0
    @ObservationIgnored private var pace = Pace.full
    @ObservationIgnored private let present: (IslandNotice) -> Void

    public init(defaults: UserDefaults, online: OnlineAccounts, present: @escaping (IslandNotice) -> Void) {
        settings = MailSettings(defaults: defaults)
        self.online = online
        self.present = present
        online.changes.append { [weak self] in self?.accountsChanged() }
    }

    /// The accounts signed in to here whose mail is shown.
    var connected: [OnlineAccount] { online.connected.filter { !settings.hiddenOnline.contains($0.id) } }

    /// The sources that are in use, by id and name.
    var sources: [(id: String, name: String)] {
        (Self.isAvailable && settings.usesMailApp ? [(Self.mailApp, "Apple Mail")] : [])
            + connected.map { ($0.id, $0.address) }
    }

    /// Everything that can announce new mail, by id and name.
    var announcers: [(id: String, name: String)] {
        connected.map { ($0.id, $0.address) }
            + (Self.isAvailable && settings.usesMailApp
                ? accounts.filter { !settings.hiddenAccounts.contains($0) }.map { ($0, $0) } : [])
    }

    /// The source on the card. One that is gone gives way to all of them.
    var source: String { sources.contains { $0.id == settings.source } ? settings.source : Self.everything }

    /// Whether the card says which account a message belongs to.
    var showsAccounts: Bool {
        source == Self.everything && announcers.count > 1 || source == Self.mailApp && accounts.count > 1
    }

    private var shown: [Inbox] {
        guard source == Self.everything else { return inboxes[source].map { [$0] } ?? [] }
        let ids = (settings.usesMailApp ? [Self.mailApp] : []) + connected.map(\.id)
        return ids.compactMap { inboxes[$0] }
    }

    var unread: Int { shown.reduce(0) { $0 + $1.unread } }

    private func ids(in source: String) -> [String] {
        sources.map(\.id).filter { [Self.everything, $0].contains(source) }
    }

    /// The newest messages of one source, or of all, and the older ones that were asked for.
    func latest(in source: String) -> [Message] {
        let shown = ids(in: source)
        return Self.merged(shown.compactMap { inboxes[$0]?.messages } + shown.compactMap { older[$0]?.messages })
    }

    /// Whether there may be more before the messages shown.
    func hasOlder(in source: String) -> Bool { ids(in: source).contains(where: isOpenEnded) }

    private func isOpenEnded(_ id: String) -> Bool {
        inboxes[id]?.messages.isEmpty == false && older[id]?.hasEnded != true
    }

    /// Reads one more page from each source.
    func loadOlder(in source: String) async {
        guard !isPaging else { return }
        isPaging = true
        defer {
            isPaging = false
            pagesRead += 1
        }
        for id in ids(in: source) where isOpenEnded(id) {
            let found = await olderPage(of: id, from: older[id]?.cursor)
            guard !Task.isCancelled else { return }
            let hidden = id == Self.mailApp ? settings.hiddenAccounts : []
            older[id, default: Older()].messages += found?.messages.filter { !hidden.contains($0.account) } ?? []
            older[id]?.cursor = found?.next
            // Without an answer it stops too, until the list is opened again.
            older[id]?.hasEnded = found?.next == nil
        }
    }

    private func olderPage(of id: String, from cursor: String?) async -> (messages: [Message], next: String?)? {
        if let account = connected.first(where: { $0.id == id }) {
            return try? await online.ask(account) { try await $0.older($1, of: account, from: cursor) }
        }
        let first = cursor.flatMap(Int.init) ?? Self.page + 1
        guard access == .granted, Automation.isRunning(Self.bundleID),
            let result = await Automation.run(Self.script(from: first), in: Self.bundleID)?.items, result.count == 3
        else { return nil }
        let rows = result[2].items
        let messages = rows.compactMap(Self.message)
        await readPreviews(of: messages, from: first)
        return (messages, rows.count == Self.page ? String(first + Self.page) : nil)
    }

    func preview(of message: Message) -> String? {
        settings.showsSubjects && settings.showsPreviews ? previews[message.id].flatMap { $0.isEmpty ? nil : $0 } : nil
    }

    /// Asks Mail for the first words of messages that have none yet, two at a time and only while someone looks. More
    /// could take longer than an answer may, and then Mail would be left alone for a minute.
    /// - Parameter first: The place of the first message in the inbox.
    private func readPreviews(of messages: [Message], from first: Int) async {
        guard settings.showsSubjects, settings.showsPreviews else { return }
        let missing = messages.indices.filter { previews[messages[$0].id] == nil }
        for start in stride(from: 0, to: missing.count, by: 2) {
            guard watchers > 0, !Task.isCancelled else { return }
            let places = missing[start..<min(start + 2, missing.count)].map { first + $0 }
            guard let found = await Automation.run(Self.previewScript(places), in: Self.bundleID)?.items else { return }
            var new = previews
            for row in found.map(\.items) where row.count == 2 {
                if let id = row[0].stringValue { new[id] = Self.firstWords(of: row[1].stringValue ?? "") }
            }
            if new != previews { previews = new }
        }
    }

    /// Mail in HTML often starts with characters nobody can see.
    nonisolated static func firstWords(of text: String) -> String {
        let visible = text.unicodeScalars.filter {
            // The joiner holds some emoji together.
            $0 == "\u{200D}"
                || $0 != "\u{034F}" && $0 != "\u{FFFC}" && $0.properties.generalCategory != .format
        }
        let words = String(String.UnicodeScalarView(visible)).split(whereSeparator: \.isWhitespace)
        return String(words.joined(separator: " ").prefix(160))
    }

    /// A message that two sources have counts once.
    private static func merged(_ lists: [[Message]]) -> [Message] {
        var seen: Set<String> = []
        return lists.joined().filter { seen.insert($0.id).inserted }.sorted { $0.date > $1.date }
    }

    /// What the inbox page shows. Every word has to be in the sender, the subject or the account.
    static func filtered(
        _ messages: [Message], isUnread: Bool, isImportant: Bool, search: String
    ) -> [Message] {
        let words = search.split(separator: " ")
        return messages.filter { message in
            (!isUnread || message.isUnread) && (!isImportant || message.isImportant)
                && words.allSatisfy { word in
                    [message.sender, message.subject, message.account].contains {
                        $0.localizedStandardContains(word)
                    }
                }
        }
    }

    /// Whether at least one source on the card could be read.
    var isReady: Bool { shown.contains { $0.checkedAt != nil } }

    /// The account on the card that needs a new sign-in.
    var signedOut: OnlineAccount? {
        connected.first {
            inboxes[$0.id]?.problem?.needsSignIn == true && [Self.everything, $0.id].contains(source)
        }
    }

    public var status: CompactStatus? {
        guard settings.showsBesideNotch, unread > 0 else { return nil }
        return CompactStatus(symbol: "envelope.fill", text: "\(unread)", tint: .blue)
    }

    public func start() {
        guard task == nil else { return }
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(appActivated), name: NSWorkspace.didActivateApplicationNotification, object: nil)
        appActivated()
        task = Task { [weak self] in
            var checkedAt = Date.distantPast
            while !Task.isCancelled {
                if -checkedAt.timeIntervalSinceNow >= self?.interval ?? 120 {
                    checkedAt = .now
                    await self?.refresh()
                }
                try? await Task.sleep(for: .seconds(self?.pace == .full ? 30 : 60), tolerance: .seconds(5))
                await self?.look()
            }
        }
    }

    /// The chosen time is for a Mac that is plugged in and in use.
    var interval: TimeInterval { Double(max(settings.minutes, pace.pick(1, easy: 5, saving: 10)) * 60) }

    public func setPace(_ pace: Pace) { self.pace = pace }

    /// Someone who reads in Mail expects the island to follow. Otherwise this only has to see what was read elsewhere.
    private var isReading: Bool {
        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Self.bundleID { readUntil = .now + 20 }
        return readUntil > .now
    }

    @objc private func appActivated() {
        guard readTask == nil, isReading else { return }
        readTask = Task { [weak self] in
            while !Task.isCancelled, self?.isReading == true {
                await self?.look()
                try? await Task.sleep(for: .seconds(self?.pace == .saving ? 6 : 3), tolerance: .milliseconds(500))
            }
            if !Task.isCancelled { self?.readTask = nil }
        }
    }

    private func pause() {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        for task in [task, readTask] { task?.cancel() }
        (task, readTask) = (nil, nil)
    }

    /// Asks Mail for one number, and for the messages only when that number is another one.
    private func look() async {
        guard task != nil, settings.usesMailApp, access == .granted, Automation.isRunning(Self.bundleID),
            let inbox = inboxes[Self.mailApp], inbox.total > 0 || readUntil > .now || watchers > 0,
            let count = await Automation.run("return unread count of inbox", in: Self.bundleID),
            count.intValue != inbox.total
        else { return }
        await refreshMailApp()
    }

    /// Keeps the card, or the page with all messages, current while it is on the screen.
    func watch() async {
        watchers += 1
        defer {
            watchers -= 1
            // The next look starts at the top again.
            if watchers == 0 {
                older = [:]
                let shown = Set(latest(in: Self.everything).map(\.id))
                previews = previews.filter { shown.contains($0.key) }
            }
        }
        await refresh(olderThan: 60)
        while !Task.isCancelled {
            let pause = pace.pick(60.0, easy: 120, saving: 300)
            try? await Task.sleep(for: .seconds(pause), tolerance: .seconds(5))
            if !Task.isCancelled { await refreshAccounts(olderThan: pause - 10) }
        }
    }

    public func stop() {
        pause()
        (inboxes, older, previews, didFail) = ([:], [:], [:], false)
    }

    public func setAwake(_ isAwake: Bool) {
        if isAwake { start() } else { pause() }
    }

    public func makeView() -> AnyView { AnyView(MailWidget(info: info, droplet: self)) }

    /// The Mail app is in use and has answered. It answers only while it is open.
    public var hasMailbox: Bool { !online.connected.isEmpty || usesMailApp }
    var usesMailApp: Bool { settings.usesMailApp && (access == .granted || inboxes[Self.mailApp] != nil) }

    /// Opens Mail if needed, asks macOS once, and leads to System Settings after a no.
    func connectMailApp() {
        settings.usesMailApp = true
        Task {
            if !Automation.isRunning(Self.bundleID) {
                Automation.launch(Self.bundleID)
                for _ in 0..<50 where !Automation.isRunning(Self.bundleID) {
                    try? await Task.sleep(for: .milliseconds(200))
                }
            }
            await connect()
            if access == .denied { Automation.openPrivacySettings() }
        }
    }

    func disconnectMailApp() {
        settings.usesMailApp = false
        (inboxes[Self.mailApp], older[Self.mailApp]) = (nil, nil)
        (accounts, previews, didFail) = ([], [:], false)
    }

    func connect() async {
        settings.usesMailApp = true
        access = await Automation.access(to: Self.bundleID, asking: true)
        await refresh()
    }

    /// - Parameter age: Accounts that were checked more recently than this are left alone.
    public func refresh(olderThan age: TimeInterval = 0) async {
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
        let result = await Automation.run(Self.script(from: 1), in: Self.bundleID)?.items ?? []
        // It may have been turned off while Mail was thinking.
        guard task != nil, settings.usesMailApp else { return }
        didFail = result.count != 3
        guard !didFail else { return }
        accounts = result[1].items.compactMap(\.stringValue)
        let found = result[2].items.compactMap(Self.message)
        update(total: result[0].intValue, found: found)
        await readPreviews(of: found, from: 1)
    }

    // MARK: Accounts

    private func accountsChanged() {
        // A new sign-in starts over, so mail that waited meanwhile is not announced as new.
        inboxes = inboxes.filter { id, inbox in
            id == Self.mailApp || inbox.problem == nil && online.connected.contains { $0.id == id }
        }
        Task { await refreshAccounts(olderThan: 60) }
    }

    private func refreshAccounts(olderThan age: TimeInterval = 0) async {
        guard task != nil, !isChecking else { return }
        isChecking = true
        defer { isChecking = false }
        for account in connected {
            if let last = inboxes[account.id]?.checkedAt, -last.timeIntervalSinceNow < age { continue }
            let known = inboxes[account.id]?.messages ?? []
            do {
                let found = try await online.ask(account) { try await $0.inbox($1, of: account, known: known) }
                guard task != nil, connected.contains(account) else { continue }
                update(account.id, total: found.unread, found: found.messages)
            } catch {
                guard task != nil, connected.contains(account) else { continue }
                inboxes[account.id, default: Inbox()].problem = error as? OnlineError ?? .offline
            }
        }
    }

    /// Announces messages that arrived since the last look, but nothing on the first one.
    func update(_ source: String = MailDroplet.mailApp, total: Int, found: [Message]) {
        let hidden = source == Self.mailApp ? settings.hiddenAccounts : []
        let visible = found.filter { !hidden.contains($0.account) }.sorted { $0.date > $1.date }
        let isFirst = inboxes[source]?.known == nil
        let known = inboxes.values.reduce(into: Set<String>()) { $0.formUnion($1.known ?? []) }
        // Mail counts all accounts together, so with a filter only the messages listed here count.
        inboxes[source] = Inbox(
            unread: hidden.isEmpty ? total : visible.count(where: \.isUnread), total: total, messages: visible,
            known: Self.remembered(inboxes[source]?.known ?? [], found), checkedAt: .now)
        let new =
            isFirst
            ? []
            : visible.filter {
                $0.isUnread && !known.contains($0.id)
                    && !settings.mutedAccounts.contains(source == Self.mailApp ? $0.account : source)
            }
        guard let first = new.first else { return }
        let subject = settings.showsSubjects ? first.subject : nil
        present(
            IslandNotice(kind: .mail, count: new.count, duration: .seconds(5), open: { [weak self] in self?.open() }) {
                AnyView(
                    MailNotice(sender: first.name, subject: subject, count: new.count) {
                        self.open(new.count == 1 ? first.url : nil)
                    })
            })
    }

    /// Grows with each message, so it starts over when it is long.
    private static func remembered(_ known: Set<String>, _ found: [Message]) -> Set<String> {
        (known.count < 2000 ? known : []).union(found.map(\.id))
    }

    /// Opens a message, or the inbox of what the card shows.
    func open(_ url: URL? = nil) {
        if let url {
            NSWorkspace.shared.open(url)
            // It is read in a moment, on the website or in Mail.
            readUntil = .now + 20
            Task {
                try? await Task.sleep(for: .seconds(8))
                await refreshAccounts(olderThan: 5)
            }
        } else if let account = connected.first(where: { $0.id == source })
            ?? (settings.usesMailApp ? nil : connected.first)
        {
            NSWorkspace.shared.open(account.page)
        } else {
            Automation.launch(Self.bundleID)
        }
    }

    private static func message(_ row: ScriptValue) -> Message? {
        let values = row.items
        guard values.count == 7, let id = values[0].stringValue, !id.isEmpty else { return nil }
        return Message(
            id: id, subject: values[1].stringValue ?? "", sender: values[2].stringValue ?? "",
            date: values[3].dateValue ?? .distantPast, account: values[4].stringValue ?? "",
            isUnread: !values[5].booleanValue, isImportant: values[6].booleanValue)
    }

    /// The places are numbers. Nothing from a message ever becomes part of a script.
    static func previewScript(_ places: [Int]) -> String {
        """
        set foundTexts to {}
        repeat with i in {\(places.map(String.init).joined(separator: ", "))}
            try
                set theMessage to message (contents of i) of inbox
                set theText to content of theMessage
                if length of theText > 1000 then set theText to text 1 thru 1000 of theText
                set end of foundTexts to {message id of theMessage, theText}
            end try
        end repeat
        return foundTexts
        """
    }

    /// Reads one page, so a large inbox stays fast.
    static func script(from first: Int) -> String {
        """
        set firstMessage to \(first)
        set lastMessage to count messages of inbox
        if lastMessage > firstMessage + \(page - 1) then set lastMessage to firstMessage + \(page - 1)
        set foundMessages to {}
        if lastMessage ≥ firstMessage then
            set {messageIDs, messageSubjects, messageSenders, messageDates, messageStates, messageFlags} to ¬
                {message id, subject, sender, date received, read status, flagged status} ¬
                    of messages firstMessage thru lastMessage of inbox
            repeat with i from 1 to count messageIDs
                set accountName to ""
                try
                    set accountName to name of account of mailbox of message (firstMessage + i - 1) of inbox
                end try
                set end of foundMessages to {item i of messageIDs, item i of messageSubjects, ¬
                    item i of messageSenders, item i of messageDates, accountName, ¬
                    item i of messageStates, item i of messageFlags}
            end repeat
        end if
        return {unread count of inbox, name of every account, foundMessages}
        """
    }
}
