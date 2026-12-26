import DesignSystem
import SwiftUI

/// The first step with mail, one menu.
public struct MailStart: View {
    private let droplet: MailDroplet
    private let turnOn: () -> Void

    /// - Parameter turnOn: Mail is off for new users, and connecting an account turns it on.
    public init(droplet: MailDroplet, turnOn: @escaping () -> Void = {}) {
        self.droplet = droplet
        self.turnOn = turnOn
    }

    public var body: some View {
        VStack(spacing: Spacing.medium) {
            EmptyMessage("Connect your mail", detail: "See the newest messages here.", symbol: "envelope")
                .fixedSize(horizontal: false, vertical: true)
            ConnectMenu(droplet: droplet, willConnect: turnOn).controlSize(.large)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The mail page: what is connected, and the newest messages of all accounts.
public struct MailBoard: View {
    private let droplet: MailDroplet
    @State private var source = MailDroplet.everything
    @State private var isUnread = false
    @State private var isImportant = false
    @State private var search = ""

    public init(droplet: MailDroplet) { self.droplet = droplet }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            if !droplet.hasMailbox {
                MailStart(droplet: droplet)
            } else {
                filters
                list
            }
            if let problem {
                HStack {
                    Label(problem, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.orange)
                    if let account = droplet.signedOut {
                        Button("Sign In") { Task { await droplet.online.signIn(to: account.provider) } }
                            .disabled(droplet.online.isSigningIn)
                    }
                }
            }
        }
        .padding(Spacing.card)
        .cardSurface(radius: Radius.widget)
        .whileVisible { await droplet.watch() }
        .onChange(of: droplet.sources.map(\.id)) { _, ids in
            if !ids.contains(source) { source = MailDroplet.everything }
        }
    }

    private var problem: String? {
        droplet.online.problem
            ?? droplet.connected.lazy.compactMap { account in
                droplet.inboxes[account.id]?.problem?.text(account.provider.name)
            }.first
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
            SearchField("Search", text: $search)
            IconButton("Check Now", symbol: "arrow.clockwise") { Task { await droplet.refresh() } }
            ConnectMenu(droplet: droplet)
        }
    }

    @ViewBuilder private var list: some View {
        let latest = droplet.latest(in: source)
        let found = MailDroplet.filtered(latest, isUnread: isUnread, isImportant: isImportant, search: search)
        if found.isEmpty {
            EmptyMessage(
                latest.isEmpty ? "No messages yet" : "Nothing matches",
                detail: latest.isEmpty
                    ? "New mail shows up here." : "Only the newest messages are searched.", symbol: "envelope.open")
        } else {
            ScrollView {
                LazyVStack(spacing: Spacing.hair) {
                    ForEach(found) { message in
                        MailRow(
                            message: message, preview: droplet.preview(of: message),
                            showsAccount: droplet.sources.count > 1
                        ) {
                            droplet.open(message.url)
                        }
                    }
                    // With a filter, few rows would show, and it would go through the whole mailbox.
                    if found.count == latest.count { OlderMail(droplet: droplet, source: source) }
                }
            }
        }
    }
}

private struct MailRow: View {
    let message: MailDroplet.Message
    let preview: String?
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
                        .font(.callout).foregroundStyle(preview == nil ? .secondary : .primary).lineLimit(1)
                    if let preview { Text(preview).font(.callout).foregroundStyle(.secondary).lineLimit(1) }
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
