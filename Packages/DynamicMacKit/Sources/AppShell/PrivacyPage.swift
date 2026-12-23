import AppKit
import BuiltInDroplets
import ClipboardKit
import CoreGraphics
import DesignSystem
import SwiftUI
import TrayKit

struct PrivacyPage: View {
    let container: AppContainer
    let storage: AppContainer.Storage
    @State private var usage: (clips: Int, bytes: Int)?
    @State private var isClearingTray = false
    @State private var canPaste = false
    @State private var canReadScreen = false

    var body: some View {
        let clipboard = storage.clipboard
        @Bindable var settings = clipboard.settings
        Section {
            Toggle("Skip text that looks like a password, key or card number", isOn: $settings.skipsSecrets)
        } header: {
            Text("Protection")
        } footer: {
            Text(
                "Copies that apps mark as private are always skipped. DynamicMac cannot recognize an ordinary password copied as plain text."
            )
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
        Section {
            LabeledContent("Clipboard history") { if let usage { Text(usage.clips, usage.bytes) } }
                .task(id: clipboard.revision) { usage = try? await clipboard.store.usage() }
            LabeledContent("File tray") { Text("\(storage.tray.items.count) items") }
            LabeledContent("Data folder") {
                Button("Show in Finder") { NSWorkspace.shared.open(container.dataDirectory) }
            }
            EraseHistoryButton(clipboard: clipboard)
            Button("Clear File Tray…", role: .destructive) { isClearingTray = true }
                .disabled(storage.tray.items.isEmpty)
                .confirmationDialog("Clear the file tray?", isPresented: $isClearingTray) {
                    Button("Clear Tray", role: .destructive) { Task { await storage.tray.clear() } }
                } message: {
                    Text(
                        "Pinned items stay. Your own files stay where they are. Text and pictures you dropped exist only in the tray, so they are deleted."
                    )
                }
        } header: {
            Text("Stored on this Mac")
        } footer: {
            Text(
                "Mail, events and what plays are never saved. The history is stored unencrypted in this Mac's user folder, like most apps' data. Turn on FileVault to protect it when the Mac is off. DynamicMac has no network access."
            )
        }
        Section { DocumentButton(.privacy) }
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
