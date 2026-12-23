import AppKit
import Carbon.HIToolbox

/// A global keyboard shortcut.
public struct Shortcut: Codable, Hashable, Sendable {
    public let keyCode: UInt32
    /// Carbon modifier flags.
    public let modifiers: UInt32

    public init(keyCode: Int, modifiers: Int) {
        self.keyCode = UInt32(keyCode)
        self.modifiers = UInt32(modifiers)
    }

    /// Accepts only combinations that cannot get in the way of typing.
    public init?(event: NSEvent) {
        let flags = event.modifierFlags
        var modifiers = 0
        if flags.contains(.command) { modifiers |= cmdKey }
        if flags.contains(.option) { modifiers |= optionKey }
        if flags.contains(.control) { modifiers |= controlKey }
        guard modifiers & (cmdKey | controlKey) != 0 else { return nil }
        if flags.contains(.shift) { modifiers |= shiftKey }
        self.init(keyCode: Int(event.keyCode), modifiers: modifiers)
    }

    public var label: String {
        var result = ""
        if modifiers & UInt32(controlKey) != 0 { result += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { result += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { result += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { result += "⌘" }
        return result + keyName
    }

    private var keyName: String {
        if let name = Self.namedKeys[Int(keyCode)] { return name }
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
            let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData)
        else { return "?" }
        let layout = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = layout.withUnsafeBytes { bytes in
            UCKeyTranslate(
                bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress, UInt16(keyCode), UInt16(kUCKeyActionDisplay),
                0,
                UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, characters.count, &length,
                &characters)
        }
        return status == noErr ? String(utf16CodeUnits: characters, count: length).uppercased() : "?"
    }

    private static let namedKeys: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_Escape: "⎋",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
    ]
}

/// Registers shortcuts that work in every app, without watching the keyboard.
@MainActor
public final class HotkeyCenter {
    private struct Registration {
        let reference: EventHotKeyRef
        let action: @MainActor () -> Void
    }

    private var registrations: [UInt32: Registration] = [:]
    private var identifiers: [String: UInt32] = [:]
    private var nextIdentifier: UInt32 = 1
    private var handler: EventHandlerRef?

    public init() {
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // The center lives as long as the app, so the unretained pointer stays valid.
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                var key = EventHotKeyID()
                GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                    MemoryLayout<EventHotKeyID>.size, nil, &key)
                guard let context else { return OSStatus(eventNotHandledErr) }
                let center = Unmanaged<HotkeyCenter>.fromOpaque(context).takeUnretainedValue()
                let identifier = key.id
                MainActor.assumeIsolated { center.registrations[identifier]?.action() }
                return noErr
            }, 1, &pressed, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    /// Replaces the shortcut for `name`. Returns `false` when macOS or another app already owns it.
    @discardableResult
    public func set(_ shortcut: Shortcut?, for name: String, action: @escaping @MainActor () -> Void) -> Bool {
        if let old = identifiers.removeValue(forKey: name), let registration = registrations.removeValue(forKey: old) {
            UnregisterEventHotKey(registration.reference)
        }
        guard let shortcut else { return true }
        let identifier = nextIdentifier
        nextIdentifier += 1
        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            shortcut.keyCode, shortcut.modifiers, EventHotKeyID(signature: 0x444D_4143, id: identifier),
            GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &reference)
        guard status == noErr, let reference else { return false }
        identifiers[name] = identifier
        registrations[identifier] = Registration(reference: reference, action: action)
        return true
    }
}
