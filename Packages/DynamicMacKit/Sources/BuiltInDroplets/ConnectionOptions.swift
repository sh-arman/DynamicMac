import AppKit
import DesignSystem
import SwiftUI

/// Whether a service is connected, with the one button that helps.
private struct ConnectionStatus: View {
    let name: String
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
        case .granted: "Connected"
        case .denied: "Turned off in System Settings"
        case .undecided: "Not connected yet"
        case .notRunning, nil: "\(name) is closed"
        }
    }
}

extension ConnectionStatus {
    init(droplet: MusicDroplet, source: MediaSource) {
        self.init(
            name: source.name, access: droplet.access[source], checkedAt: droplet.checkedAt,
            connect: { await droplet.connect([source]) }, allow: Automation.openPrivacySettings,
            open: { Automation.launch(source.bundleID) }, check: { await droplet.refresh(isWatched: true) })
    }
}

extension Set {
    /// A switch that is on while `element` is not in the set.
    @MainActor fileprivate static func isMissing(_ element: Element, from set: Binding<Set>) -> Binding<Bool> {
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

private struct Footnote: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: Players

/// What applies to every player, and which players take part.
public struct MusicOptions: View {
    private let droplet: MusicDroplet

    public init(droplet: MusicDroplet) {
        self.droplet = droplet
    }

    public var body: some View {
        @Bindable var settings = droplet.settings
        Section {
            if MusicDroplet.available.isEmpty { Footnote("This version cannot control other apps.") }
            ForEach(MusicDroplet.available) { SourceRow(droplet: droplet, source: $0) }
        } header: {
            Text("Look for music in")
        } footer: {
            Text("What plays is shown first. When several play, the first one in this list wins.")
        }
        .task { await droplet.refresh(isWatched: true) }
        Section("Show") {
            Toggle("What plays, beside the notch", isOn: $settings.showsBesideNotch)
            Toggle("Each new song for a moment", isOn: $settings.announcesTracks)
            Toggle("The card in the island, also while nothing plays", isOn: $settings.keepsCard)
            Toggle("Covers and video pictures", isOn: $settings.showsArtwork)
        }
    }
}

private struct SourceRow: View {
    let droplet: MusicDroplet
    let source: MediaSource

    var body: some View {
        @Bindable var settings = droplet.settings
        AppRow(
            bundleID: source.bundleID, name: source.name, detail: source.isBrowser ? "YouTube pages" : nil,
            access: droplet.access[source], isOn: Set.contains(source, in: $settings.sources)
        ) { await droplet.connect([source]) }
    }
}

public struct SourceOptions: View {
    private let droplet: MusicDroplet
    private let source: MediaSource

    public init(droplet: MusicDroplet, source: MediaSource) {
        self.droplet = droplet
        self.source = source
    }

    public var body: some View {
        @Bindable var settings = droplet.settings
        if !MusicDroplet.available.contains(source) {
            Section { Footnote("This version cannot control other apps.") }
        } else if !Automation.isInstalled(source.bundleID) {
            Section { Footnote("\(source.name) is not installed on this Mac.") }
        } else {
            Section {
                Toggle("Use \(source.name)", isOn: Set.contains(source, in: $settings.sources))
                    .onChange(of: settings.sources) { Task { await droplet.refresh(isWatched: true) } }
                if settings.sources.contains(source) { ConnectionStatus(droplet: droplet, source: source) }
            }
            .task { await droplet.watch(isWatched: true) }
            if settings.sources.contains(source), droplet.access[source] == .granted {
                Section("Now") { NowPlayingRow(track: droplet.tracks[source]?.first) }
            }
            Section { Footnote(explanation) }
        }
    }

    private var explanation: String {
        switch source {
        case .music: "Title, artist, cover, position and controls come from the Music app on this Mac."
        case .spotify:
            "Title, artist, position and controls come from the Spotify app on this Mac. Covers are missing, because Spotify only offers them online and DynamicMac has no internet access."
        case .safari:
            "DynamicMac checks the addresses of your tabs to find YouTube, and looks inside no other page. To pause, skip and seek, turn on Settings > Advanced > Show features for web developers in Safari, then Developer > Allow JavaScript from Apple Events. Without it, only the title is shown, and whether something plays is judged by the sound of the browser. With several videos open, that can be the wrong one. That setting lets every app you allow under Automation run scripts in your pages. Safari does not say which windows are private, so YouTube in a private window can show up too."
        case .chrome:
            "DynamicMac checks the addresses of your tabs to find YouTube, and looks inside no other page. Incognito windows are skipped. To pause, skip and seek, turn on View > Developer > Allow JavaScript from Apple Events in Chrome. Without it, only the title is shown, and whether something plays is judged by the sound of the browser. With several videos open, that can be the wrong one. That setting lets every app you allow under Automation run scripts in your pages."
        }
    }
}

public struct SiteOptions: View {
    private let droplet: MusicDroplet
    private let site: MediaSite

    public init(droplet: MusicDroplet, site: MediaSite) {
        self.droplet = droplet
        self.site = site
    }

    public var body: some View {
        @Bindable var settings = droplet.settings
        let browsers = MusicDroplet.available.filter(\.isBrowser)
        Section {
            Toggle("Use \(site.name)", isOn: Set.isMissing(site, from: $settings.skippedSites))
                .onChange(of: settings.skippedSites) { Task { await droplet.refresh(isWatched: true) } }
        }
        .task { await droplet.watch(isWatched: true) }
        if browsers.isEmpty {
            Section { Footnote("This version cannot control other apps.") }
        } else if !settings.skippedSites.contains(site) {
            Section("Look for it in") {
                ForEach(browsers) { SourceRow(droplet: droplet, source: $0) }
            }
            Section("Now") {
                NowPlayingRow(track: browsers.flatMap { droplet.tracks[$0] ?? [] }.first { $0.site == site })
            }
        }
        Section {
            Footnote(
                "\(site.name) offers no connection for Mac apps, so DynamicMac reads the page you have open in the browser. Nothing is shown when no page is open."
            )
        }
    }
}

private struct NowPlayingRow: View {
    let track: MediaSource.Track?

    var body: some View {
        if let track {
            LabeledContent {
                Text(track.isPlaying ? "Playing" : track.isControllable ? "Paused" : "Not playing")
            } label: {
                Text(track.title).lineLimit(1)
                if !track.artist.isEmpty { Text(track.artist).lineLimit(1) }
            }
        } else {
            Text("Nothing open.").foregroundStyle(.secondary)
        }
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
        if MailDroplet.isAvailable {
            Section("Connection") {
                ConnectionStatus(
                    name: "Mail", access: droplet.access, checkedAt: droplet.checkedAt,
                    problem: droplet.didFail ? "Mail did not answer. DynamicMac tries again at the next check." : nil,
                    connect: { await droplet.connect() }, allow: Automation.openPrivacySettings,
                    open: { Automation.launch(MailDroplet.bundleID) }, check: { await droplet.refresh() })
                Picker("Check every", selection: $settings.minutes) {
                    Text("Minute").tag(1)
                    Text("2 minutes").tag(2)
                    Text("5 minutes").tag(5)
                    Text("15 minutes").tag(15)
                }
                AccountsButton()
            }
            .task { await droplet.refresh() }
            if !droplet.accounts.isEmpty {
                Section("Accounts") {
                    ForEach(droplet.accounts, id: \.self) { account in
                        Toggle(account, isOn: Set.isMissing(account, from: $settings.hiddenAccounts))
                    }
                }
                .onChange(of: settings.hiddenAccounts) { Task { await droplet.refresh() } }
            }
            Section("Show") {
                Toggle("A notice for new mail", isOn: $settings.showsNotices)
                Toggle("Subjects", isOn: $settings.showsSubjects)
                Toggle("The unread count beside the notch", isOn: $settings.showsBesideNotch)
            }
            Section {
                Footnote(
                    "DynamicMac reads the sender, subject and date of the newest messages in the Mail app, never their text, and saves none of it. The new Outlook app does not let other apps read its mail, so add the Outlook account to Mail instead."
                )
            }
        } else {
            Section { Footnote("This version cannot read other apps.") }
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
        Section("Connection") {
            ConnectionStatus(
                name: "Calendar", access: droplet.access,
                checkedAt: droplet.loadedAt == .distantPast ? nil : droplet.loadedAt,
                connect: { await droplet.requestAccess() }, allow: CalendarDroplet.openPrivacySettings,
                check: { droplet.load() })
            AccountsButton()
        }
        if !droplet.sources.isEmpty {
            Section("Calendars") {
                ForEach(droplet.sources) { source in
                    DisclosureGroup(source.name) {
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
            }
        }
        Section("Show") {
            Picker("Events from", selection: $settings.days) {
                Text("Today").tag(1)
                Text("Today and tomorrow").tag(2)
                Text("The next 7 days").tag(7)
            }
            Toggle("All-day events", isOn: $settings.showsAllDay)
            Toggle("Only events with a meeting link", isOn: $settings.showsOnlyMeetings)
            Toggle("A countdown beside the notch from 10 minutes before", isOn: $settings.showsCountdown)
        }
        .onChange(of: settings.values) { droplet.load() }
        Section("Notices") {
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

/// Google and Microsoft accounts are added to macOS, which signs in and syncs. This app never sees a password.
private struct AccountsButton: View {
    var body: some View {
        LabeledContent {
            Button("Add Account…") {
                Automation.open("x-apple.systempreferences:com.apple.Internet-Accounts-Settings.extension")
            }
        } label: {
            Text("Google, Outlook and Exchange")
            Text("Add the account to this Mac once. macOS signs in and keeps it in sync.")
        }
    }
}

// MARK: Permissions

/// The macOS permissions of the calendar and of the apps DynamicMac talks to, for the privacy page.
public struct ConnectionPermissions: View {
    private let calendar: CalendarDroplet
    @State private var allowed: [String] = []

    public init(calendar: CalendarDroplet) {
        self.calendar = calendar
    }

    public var body: some View {
        PermissionRow(
            "Calendars", detail: "Shows your next events and meetings.",
            state: calendar.access == .granted ? "Allowed" : "Not allowed", isAllowed: calendar.access == .granted,
            pane: "Privacy_Calendars")
        if !Automation.permittedApps.isEmpty {
            PermissionRow(
                "Automation", detail: "Asks Mail for new messages, and players and browsers for what plays.",
                state: allowed.isEmpty
                    ? "No open app allowed" : "\(allowed.formatted(.list(type: .and))) allowed",
                isAllowed: !allowed.isEmpty, pane: "Privacy_Automation"
            )
            .task { await check() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                Task { await check() }
            }
        }
    }

    /// macOS answers only for apps that are open.
    private func check() async {
        var names: [String] = []
        let apps = [(MailDroplet.bundleID, "Mail")] + MediaSource.allCases.map { ($0.bundleID, $0.name) }
        for (id, name) in apps where Automation.permittedApps.contains(id) && Automation.isRunning(id) {
            if await Automation.access(to: id, asking: false) == .granted { names.append(name) }
        }
        allowed = names
    }
}

/// What a permission is for, whether macOS allows it, and where to change it.
public struct PermissionRow: View {
    private let title: String
    private let detail: String
    private let state: String
    private let isAllowed: Bool
    private let pane: String

    /// - Parameter pane: The list in System Settings, Privacy & Security.
    public init(_ title: String, detail: String, state: String, isAllowed: Bool, pane: String) {
        self.title = title
        self.detail = detail
        self.state = state
        self.isAllowed = isAllowed
        self.pane = pane
    }

    public var body: some View {
        LabeledContent {
            HStack(spacing: Spacing.small) {
                Label(state, systemImage: isAllowed ? "checkmark.circle.fill" : "minus.circle")
                    .foregroundStyle(isAllowed ? AnyShapeStyle(.green) : AnyShapeStyle(.secondary))
                    .font(.callout)
                Button("Change…") {
                    Automation.open("x-apple.systempreferences:com.apple.preference.security?\(pane)")
                }
                .accessibilityLabel("Change \(title)")
            }
        } label: {
            Text(title)
            Text(detail)
        }
    }
}
