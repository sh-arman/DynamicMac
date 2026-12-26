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
    /// Deletes everything DynamicMac saved, shows the app in Finder and quits. The sandbox does not let the app move
    /// itself to the Trash, and macOS tells an app nothing when somebody else does.
    func uninstall() async {
        if let installation {
            if loginItem.status != .disabled { loginItem.setEnabled(false) }
            let hasNoKeys = await integrations.online.signOutOfAll()
            let isErased = erase()
            NSWorkspace.shared.activateFileViewerSelecting([installation.app])
            finishUninstall(
                leftovers: [
                    isErased
                        ? nil
                        : "Some data could not be deleted. Delete the folder of DynamicMac in Library, Containers.",
                    hasNoKeys ? nil : OnlineAccounts.leftover,
                ].compactMap(\.self))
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

    private func finishUninstall(leftovers: [String]) {
        let alert = NSAlert()
        alert.messageText = leftovers.isEmpty ? "Your data is deleted" : "Almost everything is deleted"
        alert.informativeText =
            (leftovers + ["To finish, press Quit and move DynamicMac to the Trash. Finder shows it."])
            .joined(separator: "\n\n")
        alert.addButton(withTitle: "Quit")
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
                Button("Delete Data", role: .destructive) {
                    isRunning = true
                    Task { await container.uninstall() }
                }
            } message: {
                Text(
                    "Deletes your clipboard history, notes, tray, settings and sign-ins for good. This cannot be undone. Your own files stay where they are. Then Finder shows the app, for you to move it to the Trash."
                )
            }
    }
}
