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

    let settings: MailSettings
    private(set) var access: Automation.Access?
    private(set) var unread = 0
    private(set) var messages: [Message] = []
    private(set) var accounts: [String] = []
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
        (unread, messages) = (0, [])
    }

    public func makeView() -> AnyView { AnyView(MailWidget(info: info, droplet: self)) }

    func connect() async {
        access = await Automation.access(to: Self.bundleID, asking: true)
        await refresh()
    }

    func refresh() async {
        guard Self.isAvailable, Automation.isRunning(Self.bundleID) else {
            access = .notRunning
            return
        }
        access = await Automation.access(to: Self.bundleID, asking: false)
        guard access == .granted, let result = Automation.run(Self.script, in: Self.bundleID)?.items, result.count == 3
        else { return }
        accounts = result[1].items.compactMap(\.stringValue)
        update(total: Int(result[0].int32Value), found: result[2].items.compactMap(Self.message))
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
            IslandNotice(duration: .seconds(5)) {
                AnyView(MailNotice(title: title, detail: detail, url: new.count == 1 ? first.url : nil))
            })
    }

    private static func message(_ row: NSAppleEventDescriptor) -> Message? {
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
            HStack {
                WidgetHeader(info: info)
                Spacer()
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
                ForEach(droplet.messages.prefix(3)) { row($0) }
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
            // Reading mail blocks the main thread, so the island opens first.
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
            HStack(spacing: Spacing.snug) {
                Text(message.name).fontWeight(.semibold).lineLimit(1).layoutPriority(1)
                if droplet.settings.showsSubjects {
                    Text(message.subject).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Text(message.date, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                    .foregroundStyle(.tertiary)
                    .fixedSize()
            }
            .font(.caption)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the message in Mail")
    }
}

/// The options for mail in Settings.
public struct MailOptions: View {
    private let droplet: MailDroplet

    public init(droplet: MailDroplet) {
        self.droplet = droplet
    }

    public var body: some View {
        @Bindable var settings = droplet.settings
        if MailDroplet.isAvailable {
            LabeledContent {
                switch droplet.access {
                case .undecided: Button("Connect") { Task { await droplet.connect() } }
                case .denied: Button("Allow…") { Automation.openPrivacySettings() }
                case .notRunning, nil: Button("Open Mail") { Automation.launch(MailDroplet.bundleID) }
                case .granted: Text("Connected").foregroundStyle(.secondary)
                }
            } label: {
                HStack(spacing: Spacing.medium) {
                    AppIcon(bundleID: MailDroplet.bundleID).frame(width: 28, height: 28).accessibilityHidden(true)
                    Text("Mail app")
                }
            }
            .task { await droplet.refresh() }
            ForEach(droplet.accounts, id: \.self) { account in
                Toggle(
                    account,
                    isOn: Binding {
                        !settings.hiddenAccounts.contains(account)
                    } set: {
                        if $0 {
                            settings.hiddenAccounts.remove(account)
                        } else {
                            settings.hiddenAccounts.insert(account)
                        }
                        Task { await droplet.refresh() }
                    })
            }
            Picker("Check every", selection: $settings.minutes) {
                Text("Minute").tag(1)
                Text("2 minutes").tag(2)
                Text("5 minutes").tag(5)
                Text("15 minutes").tag(15)
            }
            Toggle("Show a notice for new mail", isOn: $settings.showsNotices)
            Toggle("Show subjects", isOn: $settings.showsSubjects)
            Toggle("Show the unread count beside the notch", isOn: $settings.showsBesideNotch)
            AccountsButton()
            Text(
                "DynamicMac reads the sender, subject and date of the newest messages in the Mail app, never their text. The new Outlook app does not let other apps read its mail, so add the Outlook account to Mail instead."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
        } else {
            Text("This version cannot read other apps.").foregroundStyle(.secondary)
        }
    }
}
