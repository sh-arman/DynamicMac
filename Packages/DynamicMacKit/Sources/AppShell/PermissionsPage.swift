import AppKit
import BuiltInDroplets
import CoreGraphics
import DesignSystem
import SwiftUI

/// Every permission in one place, each with its real state and the one button that helps.
struct PermissionsPage: View {
    let container: AppContainer
    @State private var canPaste = false
    @State private var canReadScreen = false

    var body: some View {
        let music = container.integrations.music
        if container.droplets.enabledIDs.contains(music.info.id) {
            MediaPermissions(droplet: music)
        } else {
            Section("Music and video") {
                PermissionRow(
                    music.info.name, detail: "It is turned off, so no player is asked.", state: .unknown("Off"),
                    button: "Turn On"
                ) { container.droplets.setEnabled(true, music.info.id) }
            }
        }
        Section("Calendar and mail") {
            AccountPermissions(calendar: container.integrations.calendar, mail: container.integrations.mail)
        }
        Section {
            if let clipboard = container.storage?.clipboard {
                PermissionRow(
                    "Clipboard", detail: "Save what you copy.",
                    state: clipboard.status == .blocked
                        ? .notAllowed : clipboard.status == .off ? .unknown("Not used") : .allowed,
                    button: clipboard.status == .blocked ? "Open Settings" : nil
                ) { PermissionRow.openSettings("Privacy_Pasteboard") }
                PermissionRow(
                    "Paste for you", detail: pasteDetail, state: canPaste ? .allowed : .unknown("Off"),
                    button: canPaste ? nil : "Open Settings"
                ) {
                    clipboard.requestPasteAccess()
                    PermissionRow.openSettings("Privacy_Accessibility")
                }
            }
            PermissionRow(
                "Read the screen", detail: screenDetail,
                state: canReadScreen ? .allowed : .unknown("Not allowed yet"), button: canReadScreen ? nil : "Allow"
            ) {
                CGRequestScreenCaptureAccess()
                PermissionRow.openSettings("Privacy_ScreenCapture")
            }
        } header: {
            Text("This Mac")
        } footer: {
            Text("To take a permission back, turn it off in System Settings, under Privacy & Security.")
        }
        .onAppear(perform: check)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            check()
        }
    }

    /// macOS keeps the switch of an older copy with another signature, shows it as on and does not accept it.
    private var screenDetail: String {
        let need = "Only the area you select for a screenshot or its text."
        guard !canReadScreen else { return need }
        return need
            + " Is it on in System Settings already? Remove DynamicMac from that list with −, then take a screenshot again."
    }

    private var pasteDetail: String {
        let need = "Press ⌘V for you after you pick a clip. Everything else works without it."
        guard #available(macOS 27.3, *) else { return need }
        return need + " macOS warns strongly about it, because it cannot be limited to this one key."
    }

    private func check() {
        canPaste = container.storage?.clipboard.canPaste ?? false
        canReadScreen = CGPreflightScreenCaptureAccess()
    }
}
