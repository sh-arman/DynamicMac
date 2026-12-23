import CoreAudio

/// Whether an app puts out sound right now. Core Audio tells this without a permission and without the sound itself.
nonisolated enum SoundOutput {
    /// `false` also where macOS does not know, which may be the case before version 14.2.
    static func isActive(in bundleIDPrefixes: [String]) -> Bool {
        processes.contains { process in
            guard let id = bundleID(of: process), bundleIDPrefixes.contains(where: id.hasPrefix) else { return false }
            var isActive: UInt32 = 0
            return read(kAudioProcessPropertyIsRunningOutput, of: process, into: &isActive) && isActive != 0
        }
    }

    private static var processes: [AudioObjectID] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = address(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        guard AudioObjectHasProperty(system, &address),
            AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0
        else { return [] }
        var list = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &list) == noErr else { return [] }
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

    private static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
}
