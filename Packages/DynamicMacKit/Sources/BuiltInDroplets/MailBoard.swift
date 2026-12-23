import AppKit
import DesignSystem
import SwiftUI

/// The mail page: what is connected, and the newest messages of all accounts.
public struct MailBoard: View {
    private let droplet: MailDroplet
    private let showOptions: () -> Void
    @State private var source = MailDroplet.everything
    @State private var isUnread = false
    @State private var isImportant = false
    @State private var search = ""

    public init(droplet: MailDroplet, showOptions: @escaping () -> Void) {
        self.droplet = droplet
        self.showOptions = showOptions
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            HStack(spacing: Spacing.medium) {
                ForEach(OnlineProvider.allCases) { provider in
                    OnlineCard(droplet: droplet, provider: provider, showOptions: showOptions)
                }
                MailAppCard(droplet: droplet, showOptions: showOptions)
            }
            .fixedSize(horizontal: false, vertical: true)
            if let problem = droplet.online.problem {
                Label(problem, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.orange)
            }
            VStack(spacing: Spacing.small) {
                filters
                list
            }
            .padding(Spacing.card)
            .cardSurface(radius: Radius.widget)
        }
        .whileVisible { await droplet.watch(isReader: true) }
        .onChange(of: droplet.sources.map(\.id)) { _, ids in
            if !ids.contains(source) { source = MailDroplet.everything }
        }
    }

    private var filters: some View {
        HStack(spacing: Spacing.small) {
            if droplet.sources.count > 1 {
                Picker("Inbox", selection: $source) {
                    Text("All inboxes").tag(MailDroplet.everything)
                    ForEach(droplet.sources, id: \.id) { Text($0.name).tag($0.id) }
                }
                .labelsHidden().frame(maxWidth: 240)
            }
            Chip("Unread", symbol: "envelope.badge.fill", isSelected: isUnread) { isUnread.toggle() }
            Chip("Important", symbol: "exclamationmark.circle", isSelected: isImportant) { isImportant.toggle() }
            Spacer(minLength: 0)
            TextField("Search the newest messages", text: $search)
                .textFieldStyle(.roundedBorder).frame(minWidth: 120, maxWidth: 240)
            IconButton("Check Now", symbol: "arrow.clockwise") { Task { await droplet.refresh() } }
        }
    }

    @ViewBuilder private var list: some View {
        let latest = droplet.latest(in: source)
        let found = MailDroplet.filtered(latest, isUnread: isUnread, isImportant: isImportant, search: search)
        if droplet.sources.isEmpty {
            EmptyMessage(
                "No mail connected", detail: "Connect an account above to see its newest messages here.",
                symbol: "envelope")
        } else if found.isEmpty {
            EmptyMessage(
                latest.isEmpty ? "No messages yet" : "Nothing matches",
                detail: latest.isEmpty
                    ? "The newest messages appear here once an account above is connected and was checked."
                    : "Only the newest messages of each inbox are searched.", symbol: "envelope.open")
        } else {
            ScrollView {
                LazyVStack(spacing: Spacing.hair) {
                    ForEach(found) { message in
                        MailRow(message: message, showsAccount: droplet.sources.count > 1) {
                            droplet.open(message.url)
                        }
                    }
                }
            }
        }
    }
}

private struct MailRow: View {
    let message: MailDroplet.Message
    let showsAccount: Bool
    let open: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: Spacing.medium) {
                Circle().fill(message.isUnread ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear))
                    .frame(width: 8, height: 8)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Spacing.hair) {
                    HStack(spacing: Spacing.snug) {
                        Text(message.name).fontWeight(message.isUnread ? .semibold : .regular).lineLimit(1)
                        if message.isImportant {
                            Image(systemName: "exclamationmark.circle.fill").font(.caption).foregroundStyle(.orange)
                                .accessibilityLabel("Important")
                        }
                    }
                    Text(message.subject.isEmpty ? "No subject" : message.subject)
                        .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: Spacing.small)
                VStack(alignment: .trailing, spacing: Spacing.hair) {
                    Text(message.date, format: .relative(presentation: .named)).font(.caption)
                    if showsAccount, !message.account.isEmpty { Text(message.account).font(.caption2).lineLimit(1) }
                }
                .foregroundStyle(.secondary)
                .frame(maxWidth: 200, alignment: .trailing)
            }
            .padding(.horizontal, Spacing.small)
            .padding(.vertical, Spacing.snug)
            .rowSurface(isSelected: false, isHovered: isHovered)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityValue(message.isUnread ? "Unread" : "Read")
        .accessibilityHint("Opens the message where it is")
    }
}

// MARK: Connections

/// Gmail or Outlook, with its true state and the one button that helps.
private struct OnlineCard: View {
    let droplet: MailDroplet
    let provider: OnlineProvider
    let showOptions: () -> Void

    var body: some View {
        let online = droplet.online
        let accounts = online.connected.filter { $0.provider == provider }
        let problem = accounts.compactMap { droplet.inboxes[$0.id]?.problem }.first
        let isAvailable = OnlineProvider.available.contains(provider)
        let used = accounts.filter { droplet.connected.contains($0) }
        ConnectionCard(
            name: provider.name, state: state(accounts, used, problem, isAvailable),
            detail: detail(accounts, problem, isAvailable)
        ) {
            if [.signedOut, .notAllowed].contains(problem) {
                Button("Sign In Again") { Task { await online.signIn(to: provider) } }.disabled(online.isSigningIn)
            } else if accounts.isEmpty, isAvailable {
                Button(online.isSigningIn ? "Waiting…" : "Connect") { Task { await online.signIn(to: provider) } }
                    .disabled(online.isSigningIn)
            }
            if !accounts.isEmpty { Button("Manage", action: showOptions) }
        }
    }

    private func state(
        _ accounts: [OnlineAccount], _ used: [OnlineAccount], _ problem: OnlineError?, _ isAvailable: Bool
    ) -> ConnectionState {
        if problem != nil { return .problem("Needs attention") }
        if !accounts.isEmpty {
            if used.isEmpty { return .off("Mail is off") }
            let isChecked = used.allSatisfy { droplet.inboxes[$0.id]?.checkedAt != nil }
            return isChecked ? .connected : .off("Checking…")
        }
        return .off(isAvailable ? "Not connected" : "Not ready in this version")
    }

    private func detail(_ accounts: [OnlineAccount], _ problem: OnlineError?, _ isAvailable: Bool) -> String {
        if let problem { return problem.text(provider.name) }
        if let first = accounts.first {
            return accounts.count == 1 ? first.address : "\(first.address) and \(accounts.count - 1) more"
        }
        return isAvailable
            ? "Mail and calendar. You sign in on \(provider.company)'s own page."
            : "DynamicMac is not registered with \(provider.company) yet, so nobody can sign in."
    }
}

private struct MailAppCard: View {
    let droplet: MailDroplet
    let showOptions: () -> Void

    var body: some View {
        ConnectionCard(name: "Apple Mail", state: state, detail: detail) {
            if MailDroplet.isAvailable {
                if !droplet.settings.usesMailApp {
                    Button("Turn On") {
                        droplet.settings.usesMailApp = true
                        Task { await droplet.refresh() }
                    }
                } else {
                    switch droplet.access {
                    case .granted: Button("Manage", action: showOptions)
                    case .denied: Button("Allow…") { Automation.openPrivacySettings() }
                    case .undecided: Button("Connect") { Task { await droplet.connect() } }
                    case .notRunning, nil: Button("Open Mail") { Automation.launch(MailDroplet.bundleID) }
                    }
                }
            }
        }
    }

    private var state: ConnectionState {
        guard MailDroplet.isAvailable else { return .off("Not in this version") }
        guard droplet.settings.usesMailApp else { return .off("Turned off") }
        switch droplet.access {
        case .granted: return droplet.didFail ? .problem("Did not answer") : .connected
        case .denied: return .problem("Not allowed")
        case .undecided: return .off("Not connected")
        case .notRunning, nil: return .off("Mail is closed")
        }
    }

    private var detail: String {
        guard MailDroplet.isAvailable, droplet.settings.usesMailApp else { return "The Mail app on this Mac." }
        return switch droplet.access {
        case .granted where droplet.accounts.count == 1: "1 account in the Mail app"
        case .granted: "\(droplet.accounts.count) accounts in the Mail app"
        case .denied: "Turn on Mail for DynamicMac in System Settings, under Automation."
        case .undecided: "Every account in the Mail app. macOS asks you once."
        case .notRunning, nil: "It can only be read while it is open."
        }
    }
}

enum ConnectionState: Equatable {
    case connected
    case off(String)
    case problem(String)

    var title: String {
        switch self {
        case .connected: "Connected"
        case .off(let title), .problem(let title): title
        }
    }

    var symbol: String {
        switch self {
        case .connected: "checkmark.circle.fill"
        case .off: "circle.dashed"
        case .problem: "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .connected: .green
        case .off: .secondary
        case .problem: .orange
        }
    }
}

/// One service: its name, whether it works, and what to do next.
struct ConnectionCard<Actions: View>: View {
    let name: String
    let state: ConnectionState
    let detail: String
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.snug) {
            Text(name).font(.cardTitle)
            Label(state.title, systemImage: state.symbol).font(.detail).foregroundStyle(state.color)
            Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(spacing: Spacing.snug) { actions }.quietButton().controlSize(.small)
        }
        .padding(Spacing.card)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface(radius: Radius.widget)
    }
}
