import AppKit
import CoreKit
import DesignSystem
import DropletKit
import Observation
import SwiftUI

public typealias MailSettings = PreferenceStore<MailPreferences>

public nonisolated struct MailPreferences: Preferences {
    var minutes = 2
    var hiddenAccounts: Set<String> = []
    var showsNotices = true
    var showsSubjects = true
    var showsBesideNotch = false

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case minutes = "mailMinutes"
        case hiddenAccounts = "mailHidden"
        case showsNotices = "mailNotices"
        case showsSubjects = "mailSubjects"
        case showsBesideNotch = "mailBesideNotch"
    }
}

/// Unread mail from every account in the Mail app, which can hold Gmail, Outlook and Exchange accounts.
/// The new Outlook app offers no way for other apps to read it.
@Observable
public final class MailDroplet: Droplet {
    public let info = DropletInfo(
        id: "mail", name: "Mail", symbol: "envelope.fill", summary: "Unread messages from your accounts in Mail.",
        placement: .widget, startsWide: true)

    struct Message: Identifiable, Equatable {
        /// The Message-ID header.
        let id: String
        let subject: String
        let sender: String
        let date: Date
        let account: String

        /// Opens the message in Mail.
        var url: URL? {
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

    static let bundleID = "com.apple.mail"
    static var isAvailable: Bool { Automation.permittedApps.contains(bundleID) }

    public let settings: MailSettings
    private(set) var access: Automation.Access?
    private(set) var unread = 0
    private(set) var messages: [Message] = []
    private(set) var accounts: [String] = []
    private(set) var checkedAt: Date?
    /// Mail was open and allowed, but did not answer the last time.
    private(set) var didFail = false
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var known: Set<String>?
    @ObservationIgnored private let present: (IslandNotice) -> Void

    public init(defaults: UserDefaults, present: @escaping (IslandNotice) -> Void) {
        settings = MailSettings(defaults: defaults)
        self.present = present
    }

    public var status: CompactStatus? {
        guard settings.showsBesideNotch, unread > 0 else { return nil }
        return CompactStatus(symbol: "envelope.fill", text: "\(unread)", tint: .blue)
    }

    public func start() {
        guard task == nil, Self.isAvailable else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds((self?.settings.minutes ?? 2) * 60))
            }
        }
    }

    public func stop() {
        task?.cancel()
        (task, known) = (nil, nil)
        (unread, messages, checkedAt, didFail) = (0, [], nil, false)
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

    func refresh() async {
        guard task != nil else { return }
        guard Self.isAvailable, Automation.isRunning(Self.bundleID) else {
            access = .notRunning
            return
        }
        access = await Automation.access(to: Self.bundleID, asking: false)
        guard access == .granted else { return }
        let result = await Automation.run(Self.script, in: Self.bundleID)?.items ?? []
        // It may have been turned off while Mail was thinking.
        guard task != nil else { return }
        didFail = result.count != 3
        guard !didFail else { return }
        checkedAt = .now
        accounts = result[1].items.compactMap(\.stringValue)
        update(total: result[0].intValue, found: result[2].items.compactMap(Self.message))
    }

    /// Announces messages that arrived since the last look, but nothing on the first one.
    func update(total: Int, found: [Message]) {
        let visible = found.filter { !settings.hiddenAccounts.contains($0.account) }.sorted { $0.date > $1.date }
        // Mail counts all accounts together, so with a filter only the messages listed here count.
        unread = settings.hiddenAccounts.isEmpty ? total : visible.count
        messages = visible
        let new = visible.filter { known?.contains($0.id) == false }
        known = (known ?? []).union(found.map(\.id))
        guard settings.showsNotices, let first = new.first else { return }
        let title = new.count > 1 ? "\(new.count) new messages" : first.name
        let detail = settings.showsSubjects && new.count == 1 ? first.subject : "New mail"
        present(
            IslandNotice(duration: .seconds(5), priority: .normal) {
                AnyView(MailNotice(title: title, detail: detail, url: new.count == 1 ? first.url : nil))
            })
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

private struct MailNotice: View {
    let title: String
    let detail: String
    let url: URL?

    var body: some View {
        HStack(spacing: Spacing.medium) {
            Image(systemName: "envelope.fill").font(.title2).foregroundStyle(.tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.hair) {
                Text(title).font(.headline).lineLimit(1)
                Text(detail).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            Button("Open") {
                if let url { NSWorkspace.shared.open(url) } else { Automation.launch(MailDroplet.bundleID) }
            }
            .quietButton()
            .controlSize(.small)
        }
    }
}

private struct MailWidget: View {
    let info: DropletInfo
    let droplet: MailDroplet

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.snug) {
            HStack(spacing: 0) {
                WidgetHeader(info: info, open: ("Open Mail", { Automation.launch(MailDroplet.bundleID) }))
                    .layoutPriority(1)
                if droplet.access == .granted, droplet.unread > 0 {
                    Text(droplet.unread, format: .number)
                        .font(.caption2.weight(.bold))
                        .monospacedDigit()
                        .padding(.horizontal, Spacing.snug)
                        .padding(.vertical, 1)
                        .background(.tint, in: .capsule)
                        .foregroundStyle(.white)
                        .accessibilityLabel("\(droplet.unread) unread")
                }
            }
            switch droplet.access {
            case .granted:
                if droplet.messages.isEmpty {
                    Prompt(
                        droplet.unread == 0 ? "No unread mail." : "Nothing new in the latest messages.",
                        symbol: "checkmark.circle.fill")
                }
                if !droplet.messages.isEmpty {
                    ViewThatFits(in: .vertical) {
                        ForEach([5, 4, 3, 2, 1], id: \.self) { count in
                            VStack(spacing: Spacing.small) { ForEach(droplet.messages.prefix(count)) { row($0) } }
                        }
                    }
                }
            case .undecided:
                Prompt("See unread mail from the accounts in the Mail app.", symbol: "envelope.badge.fill") {
                    Button("Connect") { Task { await droplet.connect() } }
                }
            case .denied:
                Prompt("Mail access is off.", symbol: "lock.fill") {
                    Button("Open Settings") { Automation.openPrivacySettings() }
                }
            case .notRunning, nil:
                Prompt(
                    MailDroplet.isAvailable ? "Mail is closed." : "Not available in this version.",
                    symbol: "envelope.fill"
                ) {
                    if MailDroplet.isAvailable {
                        Button("Open Mail") { Automation.launch(MailDroplet.bundleID) }
                    }
                }
            }
        }
        .task {
            // New messages would change the layout while the island opens.
            try? await Task.sleep(for: .milliseconds(600))
            while !Task.isCancelled {
                await droplet.refresh()
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }

    private func row(_ message: MailDroplet.Message) -> some View {
        Button {
            if let url = message.url { NSWorkspace.shared.open(url) }
        } label: {
            HStack(spacing: Spacing.small) {
                Text(message.name.prefix(1).uppercased())
                    .font(.cardTitle)
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(Self.color(of: message.name).gradient, in: .circle)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: Spacing.snug) {
                        Text(message.name).font(.cardTitle).lineLimit(1)
                        Spacer(minLength: 0)
                        Text(message.date, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                            .font(.caption).foregroundStyle(.tertiary).fixedSize()
                    }
                    if droplet.settings.showsSubjects {
                        Text(message.subject).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the message in Mail")
    }

    /// The same sender always has the same color.
    private static func color(of name: String) -> Color {
        let colors: [Color] = [.blue, .purple, .pink, .orange, .green, .teal, .indigo]
        return colors[name.unicodeScalars.reduce(0) { ($0 + Int($1.value)) % colors.count }]
    }
}
