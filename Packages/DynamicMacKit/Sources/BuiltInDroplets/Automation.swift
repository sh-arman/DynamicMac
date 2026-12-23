import AppKit
import Carbon
import Security

/// Talks to other apps through their public AppleScript interface, after macOS has asked the user.
enum Automation {
    enum Access: Equatable { case granted, denied, undecided, notRunning }

    /// The apps this build may talk to. A build without the entitlement, such as one for the App Store, has none,
    /// and then the features that need them stay hidden.
    static let permittedApps: Set<String> = {
        guard let task = SecTaskCreateFromSelf(nil) else { return [] }
        let key = "com.apple.security.temporary-exception.apple-events" as CFString
        return Set(SecTaskCopyValueForEntitlement(task, key, nil) as? [String] ?? [])
    }()

    private static var compiled: [String: NSAppleScript] = [:]
    /// Apps that answered slowly. AppleScript blocks the main thread, so they get a rest.
    private static var resting: [String: Date] = [:]

    static func isRunning(_ bundleID: String) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty
    }

    /// Off the main thread, because it waits while macOS shows its question.
    @concurrent nonisolated static func access(to bundleID: String, asking: Bool) async -> Access {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleID)
        return switch AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, asking) {
        case noErr: .granted
        case OSStatus(errAEEventNotPermitted): .denied
        case OSStatus(errAEEventWouldRequireUserConsent): .undecided
        default: .notRunning
        }
    }

    /// Runs only scripts written in this module. The one thing ever added to them is a number.
    /// Sending a script to a closed app would open it, so this does nothing then.
    static func run(_ body: String, in bundleID: String) -> NSAppleEventDescriptor? {
        guard isRunning(bundleID), resting[bundleID, default: .distantPast] < .now else { return nil }
        let source = """
            with timeout of 2 seconds
            tell application id "\(bundleID)"
            \(body)
            end tell
            end timeout
            """
        let script = compiled[source] ?? NSAppleScript(source: source)
        if compiled.count > 40 { compiled = [:] }
        compiled[source] = script
        var error: NSDictionary?
        let start = ContinuousClock.now
        let result = script?.executeAndReturnError(&error)
        if start.duration(to: .now) > .seconds(1) { resting[bundleID] = .now.addingTimeInterval(60) }
        return error == nil ? result : nil
    }

    static func openPrivacySettings() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
    }

    static func open(_ address: String) {
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }

    static func launch(_ bundleID: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    static func isInstalled(_ bundleID: String) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) != nil
    }
}

extension NSAppleEventDescriptor {
    var items: [NSAppleEventDescriptor] {
        numberOfItems > 0 ? (1...numberOfItems).compactMap { atIndex($0) } : []
    }
}
