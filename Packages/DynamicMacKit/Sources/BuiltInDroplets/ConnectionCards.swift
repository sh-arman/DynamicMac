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
                let isAvailable = OnlineProvider.available.contains(provider)
                Button(isAvailable ? name(provider) : "\(name(provider)) (coming soon)") {
                    willConnect()
                    Task { await online.signIn(to: provider) }
                }
                .disabled(!isAvailable || online.isSigningIn)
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
