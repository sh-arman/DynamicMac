import AppKit
import DesignSystem
import SwiftUI

/// Everything DynamicMac is connected to, each with its real state and a way to end it.
public struct ConnectedAccounts: View {
    private let calendar: CalendarDroplet
    private let mail: MailDroplet
    private let music: MusicDroplet
    private let isOn: (String) -> Bool
    private let turnOn: (String) -> Void

    /// - Parameters:
    ///   - isOn: Whether a module is in the island. One that is not does no work.
    ///   - turnOn: Connecting a service also turns on its module.
    public init(
        calendar: CalendarDroplet, mail: MailDroplet, music: MusicDroplet, isOn: @escaping (String) -> Bool,
        turnOn: @escaping (String) -> Void
    ) {
        self.calendar = calendar
        self.mail = mail
        self.music = music
        self.isOn = isOn
        self.turnOn = turnOn
    }

    public var body: some View {
        let online = mail.online
        Section {
            ForEach(online.connected) { account in
                OnlineAccountRow(
                    online: online, account: account,
                    checkedAt: [mail.inboxes[account.id]?.checkedAt, calendar.checkedAt(account)]
                        .compactMap(\.self).max(),
                    problem: mail.inboxes[account.id]?.problem ?? calendar.problems[account.id])
            }
            ForEach(OnlineProvider.available) { provider in
                LabeledContent {
                    Button(online.isSigningIn ? "Waiting…" : "Connect") {
                        turnOn(mail.info.id)
                        Task { await online.signIn(to: provider) }
                    }
                    .disabled(online.isSigningIn)
                    .accessibilityLabel("Connect \(provider.name)")
                } label: {
                    Text(
                        online.connected.contains { $0.provider == provider }
                            ? "Another \(provider.name)" : provider.name)
                    Text("Mail and calendar with one sign-in, on the page of \(provider.company).")
                }
            }
            if let problem = online.problem {
                LabeledContent {
                    if let page = online.problemPage { Link("Open Account Page", destination: page) }
                } label: {
                    Text(problem).foregroundStyle(.orange)
                }
            } else if let confirmation = online.confirmation {
                Label(confirmation, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            }
        } header: {
            Text("Accounts")
        } footer: {
            Text(
                "DynamicMac never sees your password, and saves no mail and no events on this Mac. For Outlook, use Apple Mail and Apple Calendar."
            )
        }
        Section {
            appleCalendar
            if MailDroplet.isAvailable { appleMail }
            ForEach(MusicDroplet.available.filter { Automation.isInstalled($0.bundleID) }, content: player)
            LabeledContent("What macOS allows") { Button("Permissions…", action: music.allowControls) }
        } header: {
            Text("Apps on this Mac")
        } footer: {
            Text(
                "These need no account. YouTube is read from the open tab of the browser. Disconnecting stops the reading at once, but macOS keeps its permission until you turn it off in System Settings."
            )
        }
        .task {
            calendar.readAccess()
            await mail.refresh(olderThan: 60)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            calendar.readAccess()
        }
        .whileVisible { await music.watch(isWatched: true) }
    }

    private var appleCalendar: some View {
        let fix: Fix? =
            switch calendar.access {
            case .granted: nil
            case .denied: Fix(title: "Open Settings") { calendar.connectMac() }
            case .undecided, .notRunning: Fix(title: "Allow") { calendar.connectMac() }
            }
        return ServiceRow(
            name: "Apple Calendar", state: calendar.macConnection, isUsed: calendar.settings.usesMac,
            isOn: isOn(calendar.info.id), checkedAt: calendar.loadedAt, fix: fix
        ) {
            turnOn(calendar.info.id)
            calendar.connectMac()
        } disconnect: {
            calendar.disconnectMac()
        }
    }

    private var appleMail: some View {
        let fix: Fix? =
            switch mail.access {
            case .granted: nil
            case .denied: Fix(title: "Open Settings") { Automation.openPrivacySettings() }
            case .undecided: Fix(title: "Allow") { mail.connectMailApp() }
            case .notRunning, nil: Fix(title: "Open") { Automation.launch(MailDroplet.bundleID) }
            }
        return ServiceRow(
            name: "Apple Mail", state: mail.macConnection, isUsed: mail.settings.usesMailApp, isOn: isOn(mail.info.id),
            checkedAt: mail.inboxes[MailDroplet.mailApp]?.checkedAt, fix: fix
        ) {
            turnOn(mail.info.id)
            mail.connectMailApp()
        } disconnect: {
            mail.disconnectMailApp()
        }
    }

    private func player(_ source: MediaSource) -> some View {
        let state = music.state(of: source)
        let fix: Fix? =
            switch state {
            case .closed: Fix(title: "Open") { Automation.launch(source.bundleID) }
            case .undecided: Fix(title: "Allow") { Task { await music.connect([source]) } }
            case .denied, .titlesOnly: Fix(title: "Fix…") { music.allowControls() }
            case .off, .connected, .waiting, .unavailable, .missing: nil
            }
        return ServiceRow(
            name: source.isBrowser ? "YouTube in \(source.name)" : source.name, state: state.connection,
            isUsed: music.settings.sources.contains(source), isOn: isOn(music.info.id), checkedAt: nil, fix: fix
        ) {
            turnOn(music.info.id)
            Task { await music.connect([source]) }
        } disconnect: {
            music.disconnect(source)
        }
    }
}

/// The button that helps where a connected service does not work.
private struct Fix {
    let title: String
    let action: () -> Void
}

private struct ServiceRow: View {
    let name: String
    let state: ConnectionState
    let isUsed: Bool
    let isOn: Bool
    let checkedAt: Date?
    let fix: Fix?
    let connect: () -> Void
    let disconnect: () -> Void

    var body: some View {
        let state = isUsed && !isOn ? .off("Connected, but turned off in the island") : self.state
        LabeledContent {
            if isUsed {
                if isOn, let fix { Button(fix.title, action: fix.action).accessibilityLabel("\(fix.title) \(name)") }
                Button("Disconnect", action: disconnect).accessibilityLabel("Disconnect \(name)")
            } else {
                Button("Connect", action: connect).accessibilityLabel("Connect \(name)")
            }
        } label: {
            Label {
                Text(name)
            } icon: {
                Image(systemName: state.symbol).foregroundStyle(state.color)
            }
            if state == .connected, let checkedAt, checkedAt != .distantPast {
                Text("Connected, last checked at \(checkedAt, format: .dateTime.hour().minute().second())")
            } else {
                Text(state.title)
            }
        }
    }
}

extension CalendarDroplet {
    /// The switch in the app and the permission of macOS together. One alone shows nothing.
    var macConnection: ConnectionState {
        guard settings.usesMac else { return .off("Not connected") }
        return switch access {
        case .granted: .connected
        case .denied: .problem("Not allowed in System Settings")
        case .undecided, .notRunning: .problem("Not allowed yet")
        }
    }

    /// What keeps a connected calendar from working, by name.
    public var connectionProblems: [(name: String, text: String)] {
        connected.compactMap { account in
            problems[account.id].map { (account.address, $0.text(account.provider.name)) }
        } + macConnection.problem(of: "Apple Calendar")
    }
}

extension MailDroplet {
    var macConnection: ConnectionState {
        guard settings.usesMailApp else { return .off("Not connected") }
        return switch access {
        case .granted: didFail ? .problem("Mail did not answer") : .connected
        case .denied: .problem("Not allowed in System Settings")
        case .undecided: .problem("Not allowed yet")
        case .notRunning, nil: .off("Mail is closed")
        }
    }

    public var connectionProblems: [(name: String, text: String)] {
        connected.compactMap { account in
            inboxes[account.id]?.problem.map { (account.address, $0.text(account.provider.name)) }
        } + macConnection.problem(of: "Apple Mail")
    }
}

extension MusicDroplet {
    public var connectionProblems: [(name: String, text: String)] {
        settings.sources.sorted { $0.rawValue < $1.rawValue }.filter { state(of: $0) == .denied }
            .flatMap { state(of: $0).connection.problem(of: $0.name) }
    }
}

extension ConnectionState {
    fileprivate func problem(of name: String) -> [(name: String, text: String)] {
        if case .problem(let text) = self { [(name, text)] } else { [] }
    }
}
