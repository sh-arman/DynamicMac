import AppKit
import BuiltInDroplets
import SwiftUI

/// Where macOS keeps the installed app and what it stored outside the data folder. Throwaway data has none of this, so
/// a test can never remove the real app, its data or its login item.
public nonisolated struct Installation: Sendable {
    let app: URL
    let folders: [URL]

    /// Outside the sandbox these folders belong to every app, so there is nothing to empty.
    static var current: Installation {
        let isSandboxed = URL.homeDirectory.path().contains("/Library/Containers/")
        let library = ["Caches", "HTTPStorages", "Saved Application State", "WebKit"]
            .map { URL.libraryDirectory.appending(path: $0) }
        return Installation(
            app: Bundle.main.bundleURL, folders: isSandboxed ? library + [URL.temporaryDirectory] : [])
    }
}

extension AppContainer {
    /// Deletes everything DynamicMac saved, moves the app to the Trash and quits. macOS tells an app nothing when it is
    /// dragged to the Trash, so only this can clean up.
    func uninstall() async {
        if let installation {
            if loginItem.status != .disabled { loginItem.setEnabled(false) }
            await integrations.online.signOutOfAll()
            let isTrashed = (try? await NSWorkspace.shared.recycle([installation.app])) != nil
            finishUninstall(isErased: erase(), isTrashed: isTrashed)
            if !isTrashed { NSWorkspace.shared.activateFileViewerSelecting([installation.app]) }
        }
        // Whatever still ran behind the message may have saved something again.
        erase()
        // An ordinary quit would save the notes and the windows once more.
        exit(0)
    }

    /// - Returns: Whether nothing is left.
    @discardableResult func erase() -> Bool {
        let files = FileManager.default
        let leftovers = (installation?.folders ?? []).flatMap {
            (try? files.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? []
        }
        for file in leftovers { try? files.removeItem(at: file) }
        try? files.removeItem(at: dataDirectory)
        // Keys of macOS are listed too, but an app can only remove its own.
        for key in defaults.dictionaryRepresentation().keys { defaults.removeObject(forKey: key) }
        defaults.synchronize()
        return !files.fileExists(atPath: dataDirectory.path(percentEncoded: false))
    }

    private func finishUninstall(isErased: Bool, isTrashed: Bool) {
        let alert = NSAlert()
        alert.messageText = isErased ? "Your data is deleted" : "Some data could not be deleted"
        let data = isErased ? "" : "Delete the folder of DynamicMac in Library, Containers yourself. "
        alert.informativeText =
            data
            + (isTrashed
                ? "DynamicMac is in the Trash and quits now."
                : "To finish, move DynamicMac to the Trash. Finder shows it when you press the button.")
        alert.addButton(withTitle: isTrashed ? "Quit" : "Show in Finder")
        NSApp.activate()
        alert.runModal()
    }
}

struct UninstallButton: View {
    let container: AppContainer
    @State private var isConfirming = false
    @State private var isRunning = false

    var body: some View {
        Button(isRunning ? "Uninstalling…" : "Uninstall DynamicMac…", role: .destructive) { isConfirming = true }
            .disabled(isRunning)
            .confirmationDialog("Uninstall DynamicMac and delete its data?", isPresented: $isConfirming) {
                Button("Delete Data and Uninstall", role: .destructive) {
                    isRunning = true
                    Task { await container.uninstall() }
                }
            } message: {
                Text(
                    "Deletes your clipboard history, notes, tray, settings and sign-ins for good. This cannot be undone. Your own files stay where they are."
                )
            }
    }
}
