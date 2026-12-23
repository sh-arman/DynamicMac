import AppKit

/// Knows whether one of this app's menus is open. A menu reaches past the island, so the island must wait for it.
enum MenuTracker {
    private(set) static var isMenuOpen = false
    private static var isStarted = false

    static func start() {
        guard !isStarted else { return }
        isStarted = true
        for (name, isOpen) in [(NSMenu.didBeginTrackingNotification, true), (NSMenu.didEndTrackingNotification, false)]
        {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { isMenuOpen = isOpen }
            }
        }
    }
}
