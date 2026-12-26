import AppKit
import DesignSystem
import SwiftUI

/// Whether a service is connected, with the one button that helps.
private struct ConnectionStatus: View {
    let name: String
    var connected = "Connected"
    let access: Automation.Access?
    var checkedAt: Date?
    var problem: String?
    let connect: () async -> Void
    let allow: () -> Void
    var open: () -> Void = {}
    let check: () async -> Void

    var body: some View {
        LabeledContent {
            switch access {
            case .granted: Button("Check Now") { Task { await check() } }
            case .denied: Button("Allow…", action: allow)
            case .undecided: Button("Connect") { Task { await connect() } }
            case .notRunning, nil: Button("Open \(name)", action: open)
            }
        } label: {
            Label {
                Text(title)
            } icon: {
                Image(systemName: access == .granted ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(access == .granted ? .green : .secondary)
            }
            if let problem {
                Text(problem)
            } else if access == .granted, let checkedAt {
                Text("Last checked at \(checkedAt, format: .dateTime.hour().minute().second())")
            }
        }
    }

    private var title: String {
        switch access {
        case .granted: connected
        case .denied: "Turned off in System Settings"
        case .undecided: "Not connected yet"
        case .notRunning, nil: "\(name) is closed"
        }
    }
}

extension Set {
    /// A switch that is on while `element` is not in the set.
    @MainActor static func isMissing(_ element: Element, from set: Binding<Set>) -> Binding<Bool> {
        Binding {
            !set.wrappedValue.contains(element)
        } set: {
            if $0 { set.wrappedValue.remove(element) } else { set.wrappedValue.insert(element) }
        }
    }

    @MainActor fileprivate static func contains(_ element: Element, in set: Binding<Set>) -> Binding<Bool> {
        Binding {
            set.wrappedValue.contains(element)
        } set: {
            if $0 { set.wrappedValue.insert(element) } else { set.wrappedValue.remove(element) }
        }
    }
}

// MARK: Players

/// Which players and pages count, and what is shown of them.
public struct MusicOptions: View {
    private let droplet: MusicDroplet

    public init(droplet: MusicDroplet) { self.droplet = droplet }

    public var body: some View {
        @Bindable var settings = droplet.settings
        Section("Show") {
            Toggle("What plays, beside the notch", isOn: $settings.showsBesideNotch)
            Toggle("The card, also while nothing plays", isOn: $settings.keepsCard)
            Toggle("Covers", isOn: $settings.showsArtwork)
            VideoPictureToggle(droplet: droplet).disabled(!settings.showsArtwork)
        }
        .onChange(of: settings.showsArtwork) { Task { await droplet.renewPicture() } }
        Section("From") {
            ForEach(MusicDroplet.available.filter { Automation.isInstalled($0.bundleID) }) { source in
                Toggle(source.name, isOn: Set.contains(source, in: $settings.sources))
            }
            ForEach(MediaSite.allCases) { site in
                Toggle(site.name, isOn: Set.isMissing(site, from: $settings.skippedSites))
            }
            LabeledContent("What macOS allows") { Button("Permissions…", action: droplet.allowControls) }
        }
        .onChange(of: settings.sources) { Task { await droplet.refresh(isWatched: true) } }
        .onChange(of: settings.skippedSites) { Task { await droplet.refresh(isWatched: true) } }
    }
}

// MARK: Mail

public struct MailOptions: View {
    private let droplet: MailDroplet

    public init(droplet: MailDroplet) {
        self.droplet = droplet
    }

    public var body: some View {
        @Bindable var settings = droplet.settings
        OnlineAccountsSection(
            online: droplet.online, use: "Show its mail", hidden: $settings.hiddenOnline,
            state: { (droplet.inboxes[$0.id]?.checkedAt, droplet.inboxes[$0.id]?.problem) },
            menu: ConnectMenu(droplet: droplet)
        )
        .onChange(of: settings.hiddenOnline) { Task { await droplet.refresh(olderThan: 60) } }
        if MailDroplet.isAvailable {
            Section {
                Toggle("Use the Mail app", isOn: $settings.usesMailApp)
                if settings.usesMailApp {
                    ConnectionStatus(
                        name: "Mail", access: droplet.access,
                        checkedAt: droplet.inboxes[MailDroplet.mailApp]?.checkedAt,
                        problem: droplet.didFail
                            ? "Mail did not answer. DynamicMac tries again at the next check." : nil,
                        connect: { await droplet.connect() }, allow: Automation.openPrivacySettings,
                        open: { Automation.launch(MailDroplet.bundleID) }, check: { await droplet.refresh() })
                    ForEach(droplet.accounts, id: \.self) { account in
                        Toggle(account, isOn: Set.isMissing(account, from: $settings.hiddenAccounts))
                    }
                }
            } header: {
                Text("Apple Mail")
            }
            .task { await droplet.refresh(olderThan: 60) }
            .onChange(of: [settings.usesMailApp.description] + settings.hiddenAccounts.sorted()) {
                Task { await droplet.refresh() }
            }
        }
        if !droplet.sources.isEmpty {
            Section {
                if droplet.sources.count > 1 {
                    Picker("Default", selection: $settings.source) {
                        Text("All together").tag(MailDroplet.everything)
                        ForEach(droplet.sources, id: \.id) { Text($0.name).tag($0.id) }
                    }
                }
                Picker("Check every", selection: $settings.minutes) {
                    Text("Minute").tag(1)
                    Text("2 minutes").tag(2)
                    Text("5 minutes").tag(5)
                    Text("15 minutes").tag(15)
                }
                Toggle("Subjects", isOn: $settings.showsSubjects)
                if MailDroplet.isAvailable {
                    Toggle("First words of messages in Apple Mail", isOn: $settings.showsPreviews)
                        .disabled(!settings.showsSubjects)
                }
                Toggle("The unread count beside the notch", isOn: $settings.showsBesideNotch)
            } header: {
                Text("Show")
            } footer: {
                if droplet.sources.count > 1 {
                    Text(
                        "If an account is also in the Mail app, hide it in one of them, or it counts twice."
                    )
                }
            }
            if droplet.announcers.count > 1 {
                Section("Announce new mail in") {
                    ForEach(droplet.announcers, id: \.id) { account in
                        Toggle(account.name, isOn: Set.isMissing(account.id, from: $settings.mutedAccounts))
                    }
                }
            }
        }
    }
}

/// The Gmail and Outlook accounts, on the pages of the mail and the calendar.
private struct OnlineAccountsSection: View {
    let online: OnlineAccounts
    /// What the switch of an account does on this page.
    let use: String
    @Binding var hidden: Set<String>
    let state: (OnlineAccount) -> (checkedAt: Date?, problem: OnlineError?)
    let menu: ConnectMenu

    var body: some View {
        Section {
            ForEach(online.connected) { account in
                let state = self.state(account)
                OnlineAccountRow(
                    online: online, account: account, checkedAt: state.checkedAt, problem: state.problem)
                Toggle(use, isOn: Set.isMissing(account.id, from: $hidden))
            }
            if let problem = online.problem { Text(problem).foregroundStyle(.orange) }
            LabeledContent("Add or remove") { menu }
        } header: {
            Text("Accounts")
        } footer: {
            Text("You sign in on the provider's own page. DynamicMac never sees your password.")
        }
    }
}

/// The way back into an account that needs its user.
struct SignInButtons: View {
    let online: OnlineAccounts
    let account: OnlineAccount
    let problem: OnlineError?

    var body: some View {
        if problem == .updated { Button("Keep") { Task { await online.keep(account) } } }
        if problem?.needsSignIn == true {
            Button("Sign In Again") { Task { await online.signIn(to: account.provider) } }
                .disabled(online.isSigningIn)
        }
    }
}

/// The same on a card, where a narrow one has room for a single short button.
struct CardSignInButtons: View {
    let online: OnlineAccounts
    let account: OnlineAccount
    let problem: OnlineError?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack { SignInButtons(online: online, account: account, problem: problem) }
            if problem == .updated {
                Button("Keep") { Task { await online.keep(account) } }
            } else if problem?.needsSignIn == true {
                Button("Sign In") { Task { await online.signIn(to: account.provider) } }.disabled(online.isSigningIn)
            }
        }
    }
}

private struct OnlineAccountRow: View {
    let online: OnlineAccounts
    let account: OnlineAccount
    let checkedAt: Date?
    let problem: OnlineError?
    @State private var isConfirming = false

    var body: some View {
        LabeledContent {
            SignInButtons(online: online, account: account, problem: problem)
            Button("Sign Out…") { isConfirming = true }
        } label: {
            let isFine = checkedAt != nil && problem == nil
            Label {
                Text(account.address)
            } icon: {
                Image(systemName: isFine ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(isFine ? .green : .secondary)
            }
            if let problem {
                Text(problem.text(account.provider.name))
            } else if let checkedAt, checkedAt != .distantPast {
                Text(
                    "\(account.provider.name), last checked at \(checkedAt, format: .dateTime.hour().minute().second())"
                )
            } else {
                Text(account.provider.name)
            }
        }
        .confirmationDialog("Sign out of \(account.address)?", isPresented: $isConfirming) {
            Button("Sign Out", role: .destructive) { Task { await online.signOut(of: account) } }
        } message: {
            Text(
                account.provider == .gmail
                    ? "Its mail and events leave the island. This deletes the key from your Keychain and cancels it at Google."
                    : "Its mail and events leave the island. This deletes the key from your Keychain. To cancel it at Microsoft too, remove DynamicMac on your Microsoft account page, under Privacy."
            )
        }
    }
}

// MARK: Calendar

public struct CalendarOptions: View {
    private let droplet: CalendarDroplet

    public init(droplet: CalendarDroplet) {
        self.droplet = droplet
    }

    public var body: some View {
        @Bindable var settings = droplet.settings
        OnlineAccountsSection(
            online: droplet.online, use: "Show its events", hidden: $settings.hiddenCalendars,
            state: { (droplet.checkedAt($0), droplet.problems[$0.id]) },
            menu: ConnectMenu(droplet: droplet))
        if !droplet.sources.isEmpty {
            Section("Which ones") {
                ForEach(droplet.sources) { source in
                    DisclosureGroup(source.name) { CalendarToggles(droplet: droplet, source: source) }
                }
            }
        }
        Section("Show") {
            Picker("The card shows a", selection: $settings.span) {
                ForEach(CalendarSpan.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            Toggle("All-day events", isOn: $settings.showsAllDay)
            Toggle("Only events with a meeting link", isOn: $settings.showsOnlyMeetings)
            Toggle("A countdown beside the notch from 10 minutes before", isOn: $settings.showsCountdown)
        }
        .onChange(of: settings.values) { droplet.load() }
        Section("Reminders") {
            Picker("Remind me", selection: $settings.reminderMinutes) {
                Text("Never").tag(0)
                Text("1 minute before").tag(1)
                Text("5 minutes before").tag(5)
                Text("10 minutes before").tag(10)
                Text("15 minutes before").tag(15)
            }
            if settings.reminderMinutes > 0 {
                Toggle("Only about meetings", isOn: $settings.remindsOnlyMeetings)
            }
        }
    }
}

struct CalendarToggles: View {
    let droplet: CalendarDroplet
    let source: CalendarDroplet.Source

    var body: some View {
        @Bindable var settings = droplet.settings
        ForEach(source.calendars, id: \.id) { calendar in
            Toggle(isOn: Set.isMissing(calendar.id, from: $settings.hiddenCalendars)) {
                Label {
                    Text(calendar.name)
                } icon: {
                    Circle().fill(calendar.color).frame(width: 10, height: 10)
                }
            }
        }
    }
}
