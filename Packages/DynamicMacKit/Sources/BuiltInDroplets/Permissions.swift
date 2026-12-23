import AppKit
import DesignSystem
import SwiftUI

/// What macOS or another app says about one permission.
public enum PermissionState: Equatable {
    case allowed
    case notAllowed
    /// Why it is not known, or not needed.
    case unknown(String)

    init(_ access: Automation.Access?) {
        self =
            switch access {
            case .granted: .allowed
            case .denied: .notAllowed
            case .undecided: .unknown("Not asked yet")
            case .notRunning, nil: .unknown("Closed")
            }
    }

    var title: String {
        switch self {
        case .allowed: "Allowed"
        case .notAllowed: "Not allowed"
        case .unknown(let title): title
        }
    }
}

/// One permission: what it is for, whether it is there, and the one button that helps.
public struct PermissionRow: View {
    private let title: String
    private let detail: String
    private let state: PermissionState
    private let button: String?
    private let action: () -> Void

    public init(
        _ title: String, detail: String, state: PermissionState, button: String?, action: @escaping () -> Void = {}
    ) {
        self.title = title
        self.detail = detail
        self.state = state
        self.button = button
        self.action = action
    }

    public var body: some View {
        LabeledContent {
            HStack(spacing: Spacing.small) {
                Label(state.title, systemImage: state == .allowed ? "checkmark.circle.fill" : "circle.dashed")
                    .foregroundStyle(
                        state == .allowed ? Color.green : state == .notAllowed ? .orange : .secondary
                    )
                    .font(.callout)
                if let button { Button(button, action: action).accessibilityLabel("\(button) \(title)") }
            }
        } label: {
            Text(title)
            Text(detail)
        }
    }

    /// - Parameter pane: The list in System Settings, Privacy & Security.
    public static func openSettings(_ pane: String) {
        Automation.open("x-apple.systempreferences:com.apple.preference.security?\(pane)")
    }
}

/// Players and browsers: who may be asked what plays, and whether the pages can be controlled.
public struct MediaPermissions: View {
    private let droplet: MusicDroplet

    public init(droplet: MusicDroplet) { self.droplet = droplet }

    public var body: some View {
        Section {
            ForEach(MusicDroplet.available.filter { Automation.isInstalled($0.bundleID) }) { source in
                app(source)
                if source.isBrowser, droplet.access[source] == .granted { controls(source) }
            }
            VideoPictureToggle(droplet: droplet)
        } header: {
            Text("Music and video")
        } footer: {
            Text(
                "Controls in a browser are one item in its own menu. While it is on, every app you allow under Automation can use the pages in that browser, so turn it off when you no longer need it."
            )
        }
        .whileVisible { await droplet.watch(isWatched: true) }
    }

    private func app(_ source: MediaSource) -> some View {
        let access = droplet.access[source]
        let button: String? =
            switch access {
            case .granted: nil
            case .denied: "Open Settings"
            case .undecided: "Allow"
            case .notRunning, nil: "Open"
            }
        return PermissionRow(
            source.name,
            detail: source.isBrowser ? "See which YouTube video plays." : "See what plays, pause and skip.",
            state: PermissionState(access), button: button
        ) {
            switch access {
            case .granted: break
            case .denied: Automation.openPrivacySettings()
            case .undecided: Task { await droplet.connect([source]) }
            case .notRunning, nil: Automation.launch(source.bundleID)
            }
        }
    }

    private func controls(_ source: MediaSource) -> some View {
        let canControl = droplet.tracks[source]?.first?.isControllable
        return PermissionRow(
            "Controls in \(source.name)", detail: "Pause, skip, time and channel of YouTube videos.",
            state: canControl.map { $0 ? .allowed : .notAllowed } ?? .unknown("Open a video to see"),
            button: canControl == false ? "Show Me" : nil
        ) { droplet.showSetting(of: source) }
    }
}

struct VideoPictureToggle: View {
    let droplet: MusicDroplet

    var body: some View {
        @Bindable var settings = droplet.settings
        Toggle(isOn: $settings.loadsVideoPictures) {
            Text("Pictures of videos")
            Text("Loaded from YouTube, which then sees your internet address and which video it is.")
        }
        .onChange(of: settings.loadsVideoPictures) { Task { await droplet.renewPicture() } }
    }
}

/// The calendars of this Mac and the Mail app.
public struct AccountPermissions: View {
    private let calendar: CalendarDroplet
    private let mail: MailDroplet
    @State private var mailAccess: Automation.Access?

    public init(calendar: CalendarDroplet, mail: MailDroplet) {
        self.calendar = calendar
        self.mail = mail
    }

    public var body: some View {
        PermissionRow(
            "Calendars", detail: "Show your events, and change them when you press Save.",
            state: PermissionState(calendar.access),
            button: calendar.access == .granted ? nil : calendar.access == .denied ? "Open Settings" : "Allow"
        ) {
            if calendar.access == .denied {
                CalendarDroplet.openPrivacySettings()
            } else {
                Task { await calendar.requestAccess() }
            }
        }
        if MailDroplet.isAvailable {
            PermissionRow(
                "Mail app", detail: "Show who wrote and the subject of new mail.", state: PermissionState(mailAccess),
                button: mailButton, action: allowMail
            )
            .task { await check() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                Task { await check() }
            }
        }
    }

    private var mailButton: String? {
        switch mailAccess {
        case .granted: nil
        case .denied: "Open Settings"
        case .undecided: "Allow"
        case .notRunning, nil: "Open"
        }
    }

    private func allowMail() {
        switch mailAccess {
        case .granted: break
        case .denied: Automation.openPrivacySettings()
        case .undecided:
            Task {
                await mail.connect()
                await check()
            }
        case .notRunning, nil: Automation.launch(MailDroplet.bundleID)
        }
    }

    /// macOS answers only for an app that is open.
    private func check() async {
        mailAccess =
            Automation.isRunning(MailDroplet.bundleID)
            ? await Automation.access(to: MailDroplet.bundleID, asking: false) : .notRunning
    }
}
