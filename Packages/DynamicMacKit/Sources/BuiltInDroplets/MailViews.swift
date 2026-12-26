import AppKit
import DesignSystem
import DropletKit
import SwiftUI

struct MailNotice: View {
    @Environment(\.showsNoticePreview) private var showsPreview
    let sender: String
    let subject: String?
    let count: Int
    let open: () -> Void

    var body: some View {
        let showsContent = showsPreview && count == 1
        HStack(spacing: Spacing.medium) {
            Image(systemName: "envelope.fill").font(.title2).foregroundStyle(.tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.hair) {
                Text(showsContent ? sender : NoticeKind.mail.summary(count)).font(.headline).lineLimit(1)
                Text(showsContent ? subject ?? "New mail" : "Mail").font(.callout).foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Button("Open", action: open)
                .quietButton()
                .controlSize(.small)
        }
    }
}

struct MailWidget: View {
    let info: DropletInfo
    let droplet: MailDroplet

    var body: some View {
        let messages = droplet.latest(in: droplet.source)
        VStack(alignment: .leading, spacing: Spacing.snug) {
            WidgetHeader(info: info, open: ("Open Mail", { droplet.open() })) {
                if droplet.isReady, droplet.unread > 0 {
                    Text(droplet.unread, format: .number)
                        .font(.caption2.weight(.bold))
                        .monospacedDigit()
                        .padding(.horizontal, Spacing.snug)
                        .padding(.vertical, 1)
                        .background(.tint, in: .capsule)
                        .foregroundStyle(.white)
                        .accessibilityLabel("\(droplet.unread) unread")
                }
                if droplet.sources.count > 1 { sourceMenu }
            }
            if let account = droplet.signedOut {
                Prompt(
                    droplet.inboxes[account.id]?.problem?.text(account.provider.name) ?? "",
                    symbol: "person.badge.key.fill"
                ) {
                    HStack {
                        SignInButtons(
                            online: droplet.online, account: account, problem: droplet.inboxes[account.id]?.problem)
                    }
                }
            } else if !messages.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(messages) { message in
                            CardRow(
                                message: message,
                                subject: !droplet.settings.showsSubjects
                                    ? nil : message.subject.isEmpty ? "No subject" : message.subject,
                                preview: droplet.preview(of: message),
                                account: droplet.showsAccounts ? message.account : nil
                            ) { droplet.open(message.url) }
                        }
                        OlderMail(droplet: droplet, source: droplet.source)
                    }
                }
                // The rows reach a little further, so that the pictures stand below the symbol of the card.
                .padding(.horizontal, -Spacing.snug)
                // Another account starts at its newest message.
                .id(droplet.source)
            } else if droplet.isReady {
                Prompt("No mail.", symbol: "checkmark.circle.fill")
            } else {
                setup
            }
        }
        .task {
            // New messages would change the layout while the island opens.
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { await droplet.watch() }
        }
    }

    /// The choice stays until the next one, so it is also what the card starts with.
    private var sourceMenu: some View {
        Menu {
            Picker(
                "Show",
                selection: Binding {
                    droplet.source
                } set: {
                    droplet.settings.source = $0
                }
            ) {
                Text("All").tag(MailDroplet.everything)
                ForEach(droplet.sources, id: \.id) { Text($0.name).tag($0.id) }
            }
            .pickerStyle(.inline)
        } label: {
            Text(droplet.sources.first { $0.id == droplet.source }?.name ?? "All").font(.badge).lineLimit(1)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .frame(maxWidth: 130, alignment: .trailing)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityLabel("Mail account")
    }

    /// Nothing could be read yet.
    @ViewBuilder private var setup: some View {
        if !droplet.connected.isEmpty, droplet.source != MailDroplet.mailApp {
            let isOffline = droplet.connected.contains { droplet.inboxes[$0.id]?.problem != nil }
            Prompt(isOffline ? "Your mail could not be reached." : "Checking your mail…", symbol: "envelope.fill")
        } else if droplet.access == .granted {
            Prompt(
                droplet.didFail ? "The Mail app did not answer." : "Checking your mail…", symbol: "envelope.fill")
        } else {
            Prompt("See your newest mail here.", symbol: "envelope.fill") { ConnectMenu(droplet: droplet) }
        }
    }
}

private struct CardRow: View {
    let message: MailDroplet.Message
    let subject: String?
    let preview: String?
    let account: String?
    let open: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: Spacing.small) {
                Text(message.name.prefix(1).uppercased())
                    .font(.cardTitle)
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(Self.color(of: message.name).gradient, in: .circle)
                    .opacity(message.isUnread ? 1 : 0.55)
                    .overlay(alignment: .topLeading) {
                        if message.isUnread {
                            // Inside the picture, because the list cuts off what sticks out.
                            Circle().fill(.tint).stroke(.background, lineWidth: 1.5).frame(width: 10, height: 10)
                        }
                    }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: Spacing.snug) {
                        Text(message.name).font(.cardTitle).fontWeight(message.isUnread ? .semibold : .regular)
                            .foregroundStyle(message.isUnread ? .primary : .secondary).lineLimit(1)
                            .layoutPriority(1)
                        if let account {
                            // A letter or two of it would say nothing.
                            ViewThatFits(in: .horizontal) {
                                Text(account).lineLimit(1).truncationMode(.middle).frame(idealWidth: 60)
                                Color.clear.frame(width: 0, height: 0)
                            }
                            .font(.badge).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Text(message.date, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                            .font(.detail).foregroundStyle(.secondary).fixedSize()
                    }
                    if let subject {
                        Text("\(Text(subject).foregroundStyle(message.isUnread ? .primary : .secondary))\(rest)")
                            .font(.detail).lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, Spacing.snug)
            .padding(.vertical, Spacing.hair)
            .background(.primary.opacity(isHovered ? 0.08 : 0), in: .rect(cornerRadius: Radius.small))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityValue(message.isUnread ? "Unread" : "Read")
        .accessibilityHint("Opens the message")
    }

    private var rest: Text { Text(verbatim: preview.map { "  \($0)" } ?? "").foregroundStyle(.secondary) }

    /// The same sender always has the same color.
    private static func color(of name: String) -> Color {
        let colors: [Color] = [.blue, .purple, .pink, .orange, .green, .teal, .indigo]
        return colors[name.unicodeScalars.reduce(0) { ($0 + Int($1.value)) % colors.count }]
    }
}

/// The end of a list of mail. It reads the next page when someone gets there.
struct OlderMail: View {
    let droplet: MailDroplet
    let source: String

    var body: some View {
        if droplet.hasOlder(in: source) {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(.vertical, Spacing.tiny)
                .task(id: droplet.pagesRead) { await droplet.loadOlder(in: source) }
                .accessibilityLabel("Reading older mail")
        }
    }
}
