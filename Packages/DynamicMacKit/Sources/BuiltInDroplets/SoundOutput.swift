import AppKit
import CoreAudio
import IOKit.pwr_mgt

/// Whether an app puts out sound right now. Core Audio tells this without a permission and without the sound itself.
nonisolated enum SoundOutput {
    /// `nil` where macOS does not tell, which may be the case before version 14.2.
    static func isActive(in bundleIDPrefixes: [String]) -> Bool? {
        processes?.contains { process in
            guard let id = bundleID(of: process), bundleIDPrefixes.contains(where: id.hasPrefix) else { return false }
            var isActive: UInt32 = 0
            return read(kAudioProcessPropertyIsRunningOutput, of: process, into: &isActive) && isActive != 0
        }
    }

    /// The processes of some apps. Those in `known` are not asked for their name again.
    static func processes(of bundleIDPrefixes: [String], known: Set<AudioObjectID>) -> [AudioObjectID]? {
        processes?.filter { process in
            known.contains(process)
                || bundleID(of: process).map { id in bundleIDPrefixes.contains(where: id.hasPrefix) } ?? false
        }
    }

    private static var processes: [AudioObjectID]? {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = address(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        guard AudioObjectHasProperty(system, &address),
            AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0
        else { return nil }
        var list = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &list) == noErr else { return nil }
        return Array(list.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }

    private static func bundleID(of process: AudioObjectID) -> String? {
        var id: Unmanaged<CFString>?
        guard read(kAudioProcessPropertyBundleID, of: process, into: &id) else { return nil }
        return id?.takeRetainedValue() as String?
    }

    private static func read<Value>(
        _ selector: AudioObjectPropertySelector, of object: AudioObjectID, into value: inout Value
    ) -> Bool {
        var address = address(selector)
        var size = UInt32(MemoryLayout<Value>.size)
        return withUnsafeMutablePointer(to: &value) {
            AudioObjectGetPropertyData(object, &address, 0, nil, &size, $0) == noErr
        }
    }

    static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
}

/// Whether Chrome keeps the display awake for a video. It lets go at once when the video pauses, while its sound stays
/// open for 10 more seconds. It also lets go when the video is out of sight, so letting go alone proves nothing.
nonisolated enum VideoLock {
    private static let name = "Video Wake Lock"

    static func isHeld(by bundleID: String) -> Bool {
        var list: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&list) == kIOReturnSuccess,
            let assertions = list?.takeRetainedValue() as NSDictionary?
        else { return false }
        return NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).contains { app in
            // Only this app's entries are converted, because this is asked several times a second.
            (assertions[NSNumber(value: app.processIdentifier)] as? [NSDictionary])?.contains {
                $0[kIOPMAssertionNameKey] as? String == name
            } ?? false
        }
    }
}
