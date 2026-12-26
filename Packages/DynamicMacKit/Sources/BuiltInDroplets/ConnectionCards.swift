import DesignSystem
import SwiftUI

/// The one place to connect an account, and to leave it again.
struct ConnectMenu: View {
    /// The Mail or Calendar app of this Mac.
    struct MacApp {
        let name: String
        let isConnected: Bool
        let connect: () -> Void
        /// `nil` where only System Settings can take it back.
        var disconnect: (() -> Void)?
    }

    let title: String
    let online: OnlineAccounts
    /// What to call Gmail and Outlook here.
    let name: (OnlineProvider) -> String
    let app: MacApp?
    var willConnect: () -> Void = {}
    @State private var leaving: OnlineAccount?
    /// The account whose way through macOS is on show.
    @State private var stepsFor: OnlineProvider?

    var body: some View {
        let isEmpty = online.connected.isEmpty && app?.isConnected != true
        Menu(online.isSigningIn ? "Waiting…" : isEmpty ? title : "Accounts") {
            if !isEmpty {
                Section("Connected") {
                    ForEach(online.connected) { account in
                        Menu(account.address) { Button("Sign Out…") { leaving = account } }
                    }
                    if let app, app.isConnected {
                        if let disconnect = app.disconnect {
                            Menu(app.name) { Button("Disconnect", action: disconnect) }
                        } else {
                            Text(app.name)
                        }
                    }
                }
            }
            ForEach(OnlineProvider.allCases) { provider in
                if app != nil {
                    Button("\(name(provider))…") { stepsFor = provider }.disabled(online.isSigningIn)
                } else if OnlineProvider.available.contains(provider) {
                    Button(name(provider)) { signIn(to: provider) }.disabled(online.isSigningIn)
                }
            }
            if let app, !app.isConnected {
                Button(app.name) {
                    willConnect()
                    app.connect()
                }
            }
        }
        .fixedSize()
        .accessibilityLabel(isEmpty ? title : "Accounts")
        .accessibilityIdentifier("connect")
        .sheet(item: $stepsFor) { provider in
            if let app {
                MacAccountSteps(
                    provider: provider, app: app,
                    signIn: OnlineProvider.available.contains(provider) ? { signIn(to: provider) } : nil
                ) {
                    willConnect()
                    app.connect()
                }
            }
        }
        .confirmationDialog(
            "Sign out of \(leaving?.address ?? "")?",
            isPresented: Binding {
                leaving != nil
            } set: {
                if !$0 { leaving = nil }
            }, presenting: leaving
        ) { account in
            Button("Sign Out", role: .destructive) { Task { await online.signOut(of: account) } }
        } message: { _ in
            Text("Its mail and events leave DynamicMac. Nothing changes in the account.")
        }
    }

    private func signIn(to provider: OnlineProvider) {
        willConnect()
        Task { await online.signIn(to: provider) }
    }
}

/// An account without a sign-in of its own: macOS holds it, and its Mail or Calendar app shows it here. This also works
/// where Google and Microsoft do not let this app in.
private struct MacAccountSteps: View {
    let provider: OnlineProvider
    let app: ConnectMenu.MacApp
    /// The sign-in on the page of the provider, where this app has one.
    let signIn: (() -> Void)?
    let connect: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            Text("\(provider.name) through your Mac").font(.title3.bold())
            Text("Free. Your Mac signs in, and \(app.name) passes it on to DynamicMac.").foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: Spacing.small) {
                Label("Open Internet Accounts and press Add Account.", systemImage: "1.circle.fill")
                Label(
                    provider == .gmail ? "Choose Google." : "Choose Microsoft Exchange, also for outlook.com.",
                    systemImage: "2.circle.fill")
                Label("Sign in, and leave Mail and Calendars on.", systemImage: "3.circle.fill")
                Label("Come back and press \(finish).", systemImage: "4.circle.fill")
            }
            Button("Open Internet Accounts") {
                Automation.open("x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension")
            }
            HStack {
                if let signIn {
                    Button("Sign In Here Instead") {
                        dismiss()
                        signIn()
                    }
                    .buttonStyle(.link)
                    .help("Without \(app.name). \(provider.company) shows a warning and lets in few people.")
                }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(finish) {
                    dismiss()
                    if !app.isConnected { connect() }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(Spacing.large)
        .frame(width: 400)
    }

    private var finish: String { app.isConnected ? "Done" : "Connect \(app.name)" }
}

extension ConnectMenu {
    init(droplet: MailDroplet, willConnect: @escaping () -> Void = {}) {
        self.init(
            title: "Connect Mail", online: droplet.online, name: \.name,
            app: MailDroplet.isAvailable
                ? MacApp(
                    name: "Apple Mail", isConnected: droplet.usesMailApp, connect: droplet.connectMailApp,
                    disconnect: { droplet.settings.usesMailApp = false }) : nil,
            willConnect: willConnect)
    }

    init(droplet: CalendarDroplet) {
        self.init(
            title: "Connect Calendar", online: droplet.online,
            name: { $0 == .gmail ? "Google Calendar" : "Outlook Calendar" },
            app: MacApp(
                name: "Apple Calendar", isConnected: droplet.access == .granted,
                connect: {
                    if droplet.access == .denied {
                        CalendarDroplet.openPrivacySettings()
                    } else {
                        Task { await droplet.requestAccess() }
                    }
                }))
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
