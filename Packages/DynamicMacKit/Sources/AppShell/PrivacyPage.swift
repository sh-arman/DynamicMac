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
            fact("No internet access", "Nothing you see here leaves this Mac.", "network.slash")
            fact("No account", "DynamicMac stores no passwords or sign-ins.", "person.crop.circle.badge.xmark")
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
                "Coming events are read for the island and its reminders. Never saved.")
            reader(container.integrations.mail.info, "Senders and subjects are read from the Mail app. Never saved.")
            reader(
                container.integrations.music.info,
                "Titles and covers are read from players and YouTube tabs. Never saved.")
        } header: {
            Text("What DynamicMac reads")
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
        Section("Never save copies from") {
            ForEach(settings.ignoredApps.sorted(by: { name($0) < name($1) }), id: \.self) { id in
                LabeledContent(name(id)) {
                    Button("Remove", systemImage: "minus.circle") { settings.ignoredApps.remove(id) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                }
            }
            Button("Add App…", action: addApp)
        }
        Section { DocumentButton(.privacy) }
    }

    private func fact(_ title: String, _ detail: String, _ symbol: String) -> some View {
        Label {
            Text(title)
            Text(detail).font(.callout).foregroundStyle(.secondary)
        } icon: {
            Image(systemName: symbol).foregroundStyle(.green)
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

    private func name(_ bundleID: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)?.deletingPathExtension().lastPathComponent
            ?? ClipboardPreferences.defaultIgnoredApps[bundleID] ?? bundleID
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = .applicationDirectory
        guard panel.runModal() == .OK else { return }
        storage.clipboard.settings.ignoredApps.formUnion(panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier })
    }
}
