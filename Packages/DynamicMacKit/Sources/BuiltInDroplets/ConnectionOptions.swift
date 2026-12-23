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

extension ConnectionStatus {
    init(droplet: MusicDroplet, source: MediaSource) {
        self.init(
            name: source.name, connected: source.isBrowser ? "Titles can be read" : "Connected",
            access: droplet.access[source], checkedAt: droplet.checkedAt,
            connect: { await droplet.connect([source]) }, allow: Automation.openPrivacySettings,
            open: { Automation.launch(source.bundleID) }, check: { await droplet.refresh(isWatched: true) })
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

private struct Footnote: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: Players

/// What applies to every player, and the players that are apps.
public struct MusicOptions: View {
    private let droplet: MusicDroplet

    public init(droplet: MusicDroplet) {
        self.droplet = droplet
    }

    public var body: some View {
        @Bindable var settings = droplet.settings
        Section {
            Toggle("What plays, beside the notch", isOn: $settings.showsBesideNotch)
            Toggle("The card in the island, also while nothing plays", isOn: $settings.keepsCard)
            Toggle("Covers and video pictures", isOn: $settings.showsArtwork)
        } header: {
            Text("Show")
        } footer: {
            Text("When several play, Music comes first, then Spotify, Safari and Chrome.")
        }
        .whileVisible { await droplet.watch(isWatched: true) }
        SourceSection(droplet: droplet, source: .music)
        SourceSection(droplet: droplet, source: .spotify)
    }
}

/// YouTube and YouTube Music, and the browsers they play in.
public struct YouTubeOptions: View {
    private let droplet: MusicDroplet

    public init(droplet: MusicDroplet) {
        self.droplet = droplet
    }

    public var body: some View {
        @Bindable var settings = droplet.settings
        Section {
            ForEach(MediaSite.allCases) { site in
                Toggle("Use \(site.name)", isOn: Set.isMissing(site, from: $settings.skippedSites))
            }
        } footer: {
            Text(
                "YouTube offers no connection for Mac apps, so DynamicMac reads the pages you have open in these browsers. Without the extension in Chrome or the setting in Safari it knows only the titles. Then the sound of the browser tells whether something plays, and with several videos open that can be the wrong one."
            )
        }
        .onChange(of: settings.skippedSites) { Task { await droplet.refresh(isWatched: true) } }
        .whileVisible { await droplet.watch(isWatched: true) }
        SourceSection(droplet: droplet, source: .chrome)
        if MusicDroplet.available.contains(.chrome), settings.sources.contains(.chrome),
            Automation.isInstalled(MediaSource.chrome.bundleID)
        {
            ChromeSetup(droplet: droplet)
        }
        SourceSection(droplet: droplet, source: .safari)
    }
}

private struct SourceSection: View {
    let droplet: MusicDroplet
    let source: MediaSource

    var body: some View {
        @Bindable var settings = droplet.settings
        let (isAvailable, isInstalled) = (
            MusicDroplet.available.contains(source), Automation.isInstalled(source.bundleID)
        )
        Section {
            Toggle(isOn: Set.contains(source, in: $settings.sources)) {
                HStack(spacing: Spacing.medium) {
                    AppIcon(bundleID: source.bundleID).frame(width: 28, height: 28).accessibilityHidden(true)
                    Text("Use \(source.name)")
                    if !isInstalled { Text("Not installed").foregroundStyle(.secondary) }
                }
            }
            .disabled(!isAvailable || !isInstalled)
            .onChange(of: settings.sources) { Task { await droplet.refresh(isWatched: true) } }
            if isAvailable, isInstalled, settings.sources.contains(source) {
                if source != .chrome || !droplet.chrome.isConnected {
                    ConnectionStatus(droplet: droplet, source: source)
                }
                if droplet.access[source] == .granted {
                    let track = droplet.tracks[source]?.first
                    NowPlayingRow(track: track)
                    if source == .safari, track?.isControllable == false {
                        LabeledContent {
                            Button("Allow…") { droplet.showSetting(of: source) }
                        } label: {
                            Text("Pause, skip and seek from the island")
                            Text("\(source.name) does not allow it yet. This shows where to turn it on.")
                        }
                    }
                }
            }
        } footer: {
            Text(isAvailable ? explanation : "This version cannot control other apps.")
        }
    }

    private var explanation: String {
        switch source {
        case .music: "Title, artist, cover, position and controls come from the Music app on this Mac."
        case .spotify:
            "Covers are missing, because Spotify only offers them online and DynamicMac goes online for nothing but mail and calendars."
        case .safari:
            "The setting is in Settings > Advanced > Show features for web developers, then Developer. Safari does not say which windows are private, so YouTube in a private window can show up too."
        case .chrome:
            "Incognito windows are skipped, and only YouTube pages are looked into."
        }
    }
}

/// Three steps, because Chrome lets no app install an extension by itself.
struct ChromeSetup: View {
    /// Only what was seen counts: the file was saved, the extension has answered, it is connected now.
    enum Status {
        case connected, waiting, silent, notLoaded, notStarted

        init(isConnected: Bool, isAllowed: Bool, hasAnswered: Bool, isPageOpen: Bool) {
            self =
                if isConnected { .connected } else if !isAllowed { .notStarted } else if !hasAnswered {
                    .notLoaded
                } else { isPageOpen ? .silent : .waiting }
        }

        var title: String {
            switch self {
            case .connected: "Connected"
            case .waiting: "Ready"
            case .silent: "The extension does not answer"
            case .notLoaded: "Not finished: Chrome does not have the extension yet"
            case .notStarted: "Not set up"
            }
        }

        var detail: String {
            switch self {
            case .connected: "Pause, skip and seek work from the island."
            case .waiting: "It connects when you open YouTube in Chrome."
            case .silent: "Open Chrome's extensions page and check that DynamicMac is there and turned on."
            case .notLoaded: "Do steps 2 and 3."
            case .notStarted: "Three steps, once."
            }
        }

        var symbol: String {
            switch self {
            case .connected: "checkmark.circle.fill"
            case .waiting: "checkmark.circle"
            case .silent, .notLoaded: "exclamationmark.triangle.fill"
            case .notStarted: "circle.dashed"
            }
        }

        var color: Color {
            switch self {
            case .connected, .waiting: .green
            case .silent, .notLoaded: .orange
            case .notStarted: .secondary
            }
        }
    }

    let droplet: MusicDroplet
    @State private var problem: String?
    @State private var showsSteps = false

    private var isAllowed: Bool { droplet.settings.helperPath == ChromeHelper.path }

    var body: some View {
        let status = Status(
            isConnected: droplet.chrome.isConnected, isAllowed: isAllowed,
            hasAnswered: droplet.settings.extensionVersion != nil,
            isPageOpen: droplet.tracks[.chrome]?.isEmpty == false)
        let isDone = [.connected, .waiting].contains(status)
        Section {
            LabeledContent {
                if isDone { Button(showsSteps ? "Hide Steps" : "Show Steps") { showsSteps.toggle() } }
            } label: {
                step(status.symbol, status.title, status.detail, color: status.color)
            }
            if !isDone || showsSteps { steps }
        } header: {
            Text("Pause, skip and seek in Chrome")
        } footer: {
            Text(
                "The extension works on YouTube and YouTube Music only. It tells DynamicMac the title, the position and a small picture, and sends nothing over the internet."
            )
        }
    }

    @ViewBuilder private var steps: some View {
        LabeledContent {
            Button(isAllowed ? "Save Again…" : "Save…") {
                do {
                    guard let path = try ChromeHelper.allow() else { return }
                    droplet.settings.helperPath = path
                    problem = nil
                } catch {
                    problem = error.localizedDescription
                }
            }
        } label: {
            step(
                isAllowed ? "checkmark.circle.fill" : "1.circle", "Let Chrome reach DynamicMac",
                problem ?? "Press Save in the window that opens. It adds one small file to Chrome's folder.")
        }
        LabeledContent {
            Button("Open") { Task { await ChromeHelper.openExtensions() } }
        } label: {
            step("2.circle", "Open Chrome's extensions page", "Turn on Developer mode there, at the top right.")
        }
        if let folder = ChromeLink.folder {
            LabeledContent {
                HStack(spacing: Spacing.medium) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 30))
                        .foregroundStyle(.tint)
                        .contentShape(.rect)
                        .onDrag { NSItemProvider(contentsOf: folder) ?? NSItemProvider() }
                        .help("Drag this onto the extensions page")
                        .accessibilityLabel("Folder of the extension")
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([folder]) }
                }
            } label: {
                step("3.circle", "Drag this folder onto that page", "Open YouTube pages connect at once.")
            }
        }
        LabeledContent {
            Button("Show Me") { droplet.showSetting(of: .chrome) }
        } label: {
            Text("Without the extension")
            Text(
                "Allow JavaScript from Apple Events in Chrome does the same, but lets every app you allow under Automation run scripts in all your pages."
            )
        }
    }

    private func step(_ symbol: String, _ title: String, _ detail: String, color: Color? = nil) -> some View {
        Label {
            VStack(alignment: .leading, spacing: Spacing.hair) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: symbol)
                .foregroundStyle(color ?? (symbol.hasPrefix("checkmark") ? .green : .secondary))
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
        OnlineAccountsSection(
            online: droplet.online, use: "Show its mail", hidden: $settings.hiddenOnline,
            state: { (droplet.inboxes[$0.id]?.checkedAt, droplet.inboxes[$0.id]?.problem) }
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
                    AccountsButton()
                }
            } header: {
                Text("Apple Mail")
            } footer: {
                Text(
                    "Reads the sender, subject and date of the newest messages in the Mail app, never their text. The new Outlook app does not let other apps read its mail."
                )
            }
            .task { await droplet.refresh(olderThan: 60) }
            .onChange(of: [settings.usesMailApp.description] + settings.hiddenAccounts.sorted()) {
                Task { await droplet.refresh() }
            }
        }
        if droplet.sources.isEmpty {
            Section { Footnote("Turn on at least one source to see mail in the island.") }
        } else {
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
                Toggle("The unread count beside the notch", isOn: $settings.showsBesideNotch)
            } header: {
                Text("Show")
            } footer: {
                if droplet.sources.count > 1 {
                    Text(
                        "The default is what the card shows and what its arrow opens. An account that is also in the Mail app is counted twice under All, so hide it in one of them."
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

    var body: some View {
        Section {
            ForEach(online.connected) { account in
                let state = self.state(account)
                OnlineAccountRow(
                    online: online, account: account, checkedAt: state.checkedAt, problem: state.problem)
                Toggle(use, isOn: Set.isMissing(account.id, from: $hidden))
            }
            ForEach(OnlineProvider.allCases) { provider in
                let isAvailable = OnlineProvider.available.contains(provider)
                LabeledContent {
                    if isAvailable {
                        Button("Connect…") { Task { await online.signIn(to: provider) } }
                            .disabled(online.isSigningIn)
                    } else {
                        Text("Not ready in this version")
                    }
                } label: {
                    Text(
                        online.connected.contains { $0.provider == provider }
                            ? "Another \(provider.name) account" : provider.name)
                    Text(
                        isAvailable
                            ? "Mail and calendar. You sign in on \(provider.company)'s own page."
                            : "DynamicMac is not registered with \(provider.company) yet.")
                }
            }
            if let problem = online.problem { Text(problem).foregroundStyle(.orange) }
        } header: {
            Text("Gmail and Outlook")
        } footer: {
            Text(
                "DynamicMac asks Google and Microsoft, straight from this Mac, for the sender, subject, date and state of the newest messages, and for the title, time, place and meeting link of events in your main calendar. It cannot read the text of a message or change anything. The key to each account is in your Keychain. DynamicMac never sees your password."
            )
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
            if [.signedOut, .notAllowed].contains(problem) {
                Button("Connect…") { Task { await online.signIn(to: account.provider) } }
                    .disabled(online.isSigningIn)
            }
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
            state: { (droplet.checkedAt($0), droplet.problems[$0.id]) })
        Section("Calendars on this Mac") {
            ConnectionStatus(
                name: "Calendar", access: droplet.access,
                checkedAt: droplet.loadedAt == .distantPast ? nil : droplet.loadedAt,
                connect: { await droplet.requestAccess() }, allow: CalendarDroplet.openPrivacySettings,
                check: { droplet.checkAgain() })
            AccountsButton()
        }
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
