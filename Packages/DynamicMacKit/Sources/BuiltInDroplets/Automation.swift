import AppKit
import Carbon
import OSAKit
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

    nonisolated static func isRunning(_ bundleID: String) -> Bool {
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
    static func run(_ body: String, in bundleID: String) async -> ScriptValue? {
        await ScriptRunner.shared.run(body, in: bundleID)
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

/// Runs AppleScript on a queue of its own, one script after another, so a slow app never stops the interface.
actor ScriptRunner {
    static let shared = ScriptRunner()

    private let queue = DispatchSerialQueue(label: "DynamicMac.scripts", qos: .utility)
    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private var language: OSALanguageInstance?
    private var compiled: [String: OSAScript] = [:]
    /// Apps that did not answer in time get a rest, so that the others are not kept waiting. It grows with each time:
    /// a browser that only loads a page answers again soon.
    private var resting: [String: (until: Date, count: Int)] = [:]

    /// Sending a script to a closed app would open it, so this does nothing then.
    func run(_ body: String, in bundleID: String) -> ScriptValue? {
        guard Automation.isRunning(bundleID), resting[bundleID].map({ $0.until < .now }) ?? true else { return nil }
        let start = ContinuousClock.now
        let result = execute(
            """
            with timeout of 2 seconds
            tell application id "\(bundleID)"
            \(body)
            end tell
            end timeout
            """)
        if start.duration(to: .now) > .seconds(1.9) {
            let count = (resting[bundleID]?.count ?? 0) + 1
            resting[bundleID] = (.now.addingTimeInterval(Self.rest(after: count)), count)
        } else {
            resting[bundleID] = nil
        }
        return result
    }

    /// 3, 12, 48, and then 60 seconds.
    static func rest(after count: Int) -> TimeInterval { min(3 * pow(4, Double(min(count, 5) - 1)), 60) }

    func execute(_ source: String) -> ScriptValue? {
        guard let language = language ?? makeLanguage() else { return nil }
        self.language = language
        if compiled.count > 40 { compiled = [:] }
        let script =
            compiled[source] ?? OSAScript(source: source, from: nil, languageInstance: language, using: [])
        compiled[source] = script
        // This runs every few seconds, and the queue decides by itself when to free what a script leaves behind.
        return autoreleasepool {
            var error: NSDictionary?
            let result = script.executeAndReturnError(&error)
            return error == nil ? result.map(ScriptValue.init) : nil
        }
    }

    private func makeLanguage() -> OSALanguageInstance? {
        guard let language = OSALanguage(forName: "AppleScript"), language.isThreadSafe else { return nil }
        return OSALanguageInstance(language: language)
    }
}

/// The answer of a script, copied out so that it can leave the queue.
nonisolated struct ScriptValue: Sendable {
    let items: [ScriptValue]
    let stringValue: String?
    let doubleValue: Double
    let booleanValue: Bool
    let dateValue: Date?
    /// Only for other values, such as a picture.
    let data: Data?

    init(_ descriptor: NSAppleEventDescriptor) {
        let count = descriptor.numberOfItems
        items = count > 0 ? (1...count).compactMap { descriptor.atIndex($0).map(ScriptValue.init) } : []
        let isList = descriptor.descriptorType == typeAEList
        stringValue = isList ? nil : descriptor.stringValue
        doubleValue = isList ? 0 : descriptor.doubleValue
        booleanValue = !isList && descriptor.booleanValue
        dateValue = isList ? nil : descriptor.dateValue
        let isText = [typeUnicodeText, typeUTF8Text, typeUTF16ExternalRepresentation].contains(
            descriptor.descriptorType)
        data = isList || isText ? nil : descriptor.data
    }

    /// A script can answer anything, and a huge number must not stop the app.
    var intValue: Int { Int(exactly: doubleValue.rounded()) ?? 0 }
}
