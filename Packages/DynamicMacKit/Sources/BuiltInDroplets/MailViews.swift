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
                    Button("Connect") { Task { await droplet.online.signIn(to: account.provider) } }
                }
            } else if !droplet.messages.isEmpty {
                ViewThatFits(in: .vertical) {
                    ForEach([5, 4, 3, 2, 1], id: \.self) { count in
                        VStack(spacing: Spacing.small) { ForEach(droplet.messages.prefix(count)) { row($0) } }
                    }
                }
            } else if droplet.isReady {
                Prompt(
                    droplet.unread == 0 ? "No unread mail." : "Nothing new in the latest messages.",
                    symbol: "checkmark.circle.fill")
            } else {
                setup
            }
        }
        .task {
            // New messages would change the layout while the island opens.
            try? await Task.sleep(for: .milliseconds(600))
            while !Task.isCancelled {
                await droplet.refresh(olderThan: 60)
                try? await Task.sleep(for: .seconds(20))
            }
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
        } else if !MailDroplet.isAvailable || !droplet.settings.usesMailApp {
            Prompt("Sign in to see your unread mail.", symbol: "envelope.fill") { signInButtons }
        } else {
            switch droplet.access {
            case .denied:
                Prompt("Access to the Mail app is off.", symbol: "lock.fill") {
                    Button("Open Settings") { Automation.openPrivacySettings() }
                    signInButtons
                }
            case .notRunning, nil:
                Prompt("The Mail app is closed.", symbol: "envelope.fill") {
                    Button("Open Mail") { Automation.launch(MailDroplet.bundleID) }
                    signInButtons
                }
            case .undecided:
                Prompt("See unread mail from the Mail app.", symbol: "envelope.badge.fill") {
                    Button("Connect") { Task { await droplet.connect() } }
                    signInButtons
                }
            case .granted:
                Prompt(
                    droplet.didFail ? "The Mail app did not answer." : "Checking your mail…", symbol: "envelope.fill")
            }
        }
    }

    private var signInButtons: some View { SignInButtons(online: droplet.online) }

    private func row(_ message: MailDroplet.Message) -> some View {
        Button {
            droplet.open(message.url)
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
                            .font(.detail).foregroundStyle(.tertiary).fixedSize()
                    }
                    if droplet.settings.showsSubjects {
                        Text(message.subject).font(.detail).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the message")
    }

    /// The same sender always has the same color.
    private static func color(of name: String) -> Color {
        let colors: [Color] = [.blue, .purple, .pink, .orange, .green, .teal, .indigo]
        return colors[name.unicodeScalars.reduce(0) { ($0 + Int($1.value)) % colors.count }]
    }
}

/// One button for each provider. Signing in brings the mail and the calendar.
struct SignInButtons: View {
    let online: OnlineAccounts

    var body: some View {
        ForEach(OnlineProvider.available) { provider in
            Button(provider.name) { Task { await online.signIn(to: provider) } }
                .disabled(online.isSigningIn)
                .accessibilityLabel("Connect \(provider.name)")
        }
    }
}
