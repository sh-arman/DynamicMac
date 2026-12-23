import Carbon.HIToolbox
import CoreGraphics

/// Presses Command-V in the app the user was working in.
public protocol KeyPoster: Sendable {
    var isAllowed: Bool { get }
    /// Shows the system request. The answer arrives later, so check `isAllowed` again.
    func requestAccess()
    func paste()
}

public struct SystemKeyPoster: KeyPoster {
    public init() {}

    public var isAllowed: Bool { CGPreflightPostEventAccess() }

    public func requestAccess() { CGRequestPostEventAccess() }

    public func paste() {
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: isDown)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
    }
}
