import AppKit

/// Tells background work when nobody can be using the Mac. Create one and keep it for the app's lifetime.
@MainActor
public final class SystemActivity {
    public private(set) var isAwake = true

    public init(onChange: @escaping @MainActor (_ isAwake: Bool) -> Void) {
        let changes: [(Notification.Name, Bool)] = [
            (NSWorkspace.screensDidSleepNotification, false), (NSWorkspace.screensDidWakeNotification, true),
            (NSWorkspace.sessionDidResignActiveNotification, false),
            (NSWorkspace.sessionDidBecomeActiveNotification, true),
        ]
        for (name, isAwake) in changes {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) {
                [weak self] _ in
                MainActor.assumeIsolated {
                    self?.isAwake = isAwake
                    onChange(isAwake)
                }
            }
        }
    }
}
