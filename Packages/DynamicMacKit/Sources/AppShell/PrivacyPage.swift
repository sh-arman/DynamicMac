import AppKit
import BuiltInDroplets
import ClipboardKit
import CoreGraphics
import DesignSystem
import DropletKit
import SwiftUI

struct PrivacyPage: View {
    let container: AppContainer
    let storage: AppContainer.Storage
    @State private var canPaste = false
    @State private var canReadScreen = false

    var body: some View {
        let clipboard = storage.clipboard
        @Bindable var settings = clipboard.settings
        Section {
            let online = container.integrations.online.services
            if online.isEmpty {
                fact(
                    "Nothing goes online",
                    "DynamicMac uses the internet only after you sign in to Gmail or Outlook here.",
                    "network.slash")
            } else {
                fact(
                    "Online only for your mail and calendar",
                    "It only asks \(online.formatted(.list(type: .and))) for what DynamicMac shows. Your copies, files and notes never leave this Mac.",
                    "envelope.badge.shield.half.filled")
            }
            fact(
                "No passwords",
                "You sign in on the page of Google or Microsoft. The key to the account is in your Keychain.",
                "key.fill")
            fact("No tracking", "No ads, no statistics and no account with DynamicMac.", "eye.slash.fill")
        }
        Section {
            LabeledContent {
                switch clipboard.status {
                case .watching: PauseMenu("Pause", clipboard: clipboard).fixedSize()
                case .paused: Button("Resume") { clipboard.resume() }
                case .off, .blocked: Button("Settings") { container.settingsPage = .clipboard }
                }
            } label: {
                Text("Clipboard")
                Text("Saved on this Mac until you delete it, or for as long as you chose.")
            }
            reader(
                container.integrations.calendar.info,
                "Events are read from this Mac and the accounts you connect, for the island, the calendar window and reminders. An event changes only when you press Save or Delete."
            )
            reader(
                container.integrations.mail.info,
                "Senders and subjects of unread mail are read from the accounts you connect. Never saved.")
            reader(
                container.integrations.music.info,
                "Titles and covers are read from players and YouTube tabs, also by the extension in Chrome if you added it. Never saved."
            )
            reader(
                container.tools.system.info, "Numbers about this Mac, and how busy the open apps are. Never saved.")
            reader(
                container.tools.downloads.info,
                "Names of the files in the folder you pick under Downloads. Without a folder, nothing. Never saved.")
            LabeledContent {
                Button("Settings") { container.settingsPage = .capture }
            } label: {
                Text("Screenshots")
                Text("New pictures in the folder you pick go to the clipboard history. Without a folder, nothing.")
            }
            LabeledContent {
                Button("Settings") { container.settingsPage = .cleaner }
            } label: {
                Text("Cleaner")
                Text("Looks only in the folders you allow, and only when you press Scan. Names are never saved.")
            }
            LabeledContent {
                Button("Settings") { container.settingsPage = .notes }
            } label: {
                Text("Notes")
                Text("What you write is saved on this Mac until you delete it.")
            }
            LabeledContent {
                Button("Settings") { container.settingsPage = .calculator }
            } label: {
                Text("Calculator")
                Text("Your last 50 results are saved on this Mac, unless you turn that off.")
            }
        } header: {
            Text("What DynamicMac reads and keeps")
        } footer: {
            Text("Turning one off stops all reading at once.")
        }
        Section {
            Toggle("Skip text that looks like a password, key or card number", isOn: $settings.skipsSecrets)
        } header: {
            Text("Protection")
        } footer: {
            Text(
                "Copies that apps mark as private are always skipped. DynamicMac cannot recognize an ordinary password copied as plain text."
            )
        }
        Section {
            PermissionRow(
                "Clipboard", detail: "Saves what you copy.",
                state: clipboard.status == .blocked ? "Blocked" : clipboard.status == .off ? "Not used" : "Allowed",
                isAllowed: clipboard.status != .blocked && clipboard.status != .off, pane: "Privacy_Pasteboard")
            PermissionRow(
                "Accessibility", detail: "Presses ⌘V for you, only if you turn on pasting right away.",
                state: canPaste ? "Allowed" : "Not allowed", isAllowed: canPaste, pane: "Privacy_Accessibility")
            PermissionRow(
                "Screen Recording", detail: "Reads the area you select with Copy Text from Screen.",
                state: canReadScreen ? "Allowed" : "Not allowed", isAllowed: canReadScreen,
                pane: "Privacy_ScreenCapture")
            ConnectionPermissions(calendar: container.integrations.calendar)
        } header: {
            Text("Permissions")
        } footer: {
            Text("macOS asks before each one. To take one back, turn it off in System Settings.")
        }
        .onAppear(perform: check)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            check()
        }
        IgnoredApps(settings: settings)
        Section { DocumentButton(.privacy) }
    }

    private func fact(_ title: String, _ detail: String, _ symbol: String) -> some View {
        Label {
            Text(title)
            Text(detail).font(.callout).foregroundStyle(.secondary)
        } icon: {
            Image(systemName: symbol).foregroundStyle(.green).frame(width: 20)
        }
    }

    private func reader(_ info: DropletInfo, _ detail: String) -> some View {
        Toggle(
            isOn: Binding {
                container.droplets.enabledIDs.contains(info.id)
            } set: {
                container.droplets.setEnabled($0, info.id)
            }
        ) {
            Text(info.name)
            Text(detail)
        }
    }

    private func check() {
        canPaste = storage.clipboard.canPaste
        canReadScreen = CGPreflightScreenCaptureAccess()
    }
}

/// The apps whose copies are never saved. The ones on this Mac come first, and the rest fold away.
private struct IgnoredApps: View {
    let settings: ClipboardSettings

    var body: some View {
        let apps = settings.ignoredApps.map { (id: $0, name: Self.name($0), isInstalled: Self.url($0) != nil) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        let (installed, missing) = (apps.filter(\.isInstalled), apps.filter { !$0.isInstalled })
        Section {
            if !installed.isEmpty { grid(installed.map { ($0.id, $0.name) }) }
            if !missing.isEmpty {
                DisclosureGroup("\(missing.count) more, not on this Mac") {
                    grid(missing.map { ($0.id, $0.name) })
                }
            }
            Button("Add App…", action: add)
        } header: {
            Text("Never save copies from")
        } footer: {
            Text("Password managers are protected from the start, also those you install later.")
        }
    }

    private func grid(_ apps: [(id: String, name: String)]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: Spacing.small)], spacing: Spacing.small) {
            ForEach(apps, id: \.id) { app in
                HStack(spacing: Spacing.small) {
                    AppIcon(bundleID: app.id).frame(width: 26, height: 26).accessibilityHidden(true)
                    Text(app.name).lineLimit(1).help(app.name)
                    Spacer(minLength: 0)
                    Button("Remove \(app.name)", systemImage: "xmark.circle.fill") {
                        settings.ignoredApps.remove(app.id)
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(.tertiary)
                    .help("Save copies from \(app.name) again")
                }
                .padding(.horizontal, Spacing.small)
                .frame(height: 38)
                .background(.primary.opacity(0.05), in: .rect(cornerRadius: Radius.control))
            }
        }
        .padding(.vertical, Spacing.tiny)
    }

    private static func url(_ bundleID: String) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
    }

    private static func name(_ bundleID: String) -> String {
        url(bundleID)?.deletingPathExtension().lastPathComponent
            ?? ClipboardPreferences.defaultIgnoredApps[bundleID] ?? bundleID
    }

    private func add() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = .applicationDirectory
        guard panel.runModal() == .OK else { return }
        settings.ignoredApps.formUnion(panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier })
    }
}
