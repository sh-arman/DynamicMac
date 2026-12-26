import CoreAudio
import Foundation

/// Tells when one of some apps starts or stops putting out sound, so that nobody has to keep asking.
final class SoundWatch {
    /// Core Audio calls from a thread of its own.
    private nonisolated final class Signal: Sendable {
        let send: @Sendable () -> Void
        init(_ send: @escaping @Sendable () -> Void) { self.send = send }
    }

    private nonisolated static let listener: AudioObjectPropertyListenerProc = { _, _, _, context in
        if let context { Unmanaged<Signal>.fromOpaque(context).takeUnretainedValue().send() }
        return noErr
    }

    /// macOS never reports a change of `kAudioProcessPropertyIsRunningOutput`, although reading it works. This one also
    /// counts the microphone, so it only says that it is time to look.
    private nonisolated static let running = kAudioProcessPropertyIsRunning

    private let prefixes: [String]
    private let onChange: () -> Void
    /// Never freed: Core Audio may still be on its way here after a listener was removed.
    private var context: UnsafeMutableRawPointer?
    private var watched: Set<AudioObjectID> = []
    private var isActive = false

    /// - Parameter prefixes: How the bundle identifiers of the apps begin.
    init(prefixes: [String], onChange: @escaping () -> Void) {
        self.prefixes = prefixes
        self.onChange = onChange
    }

    /// Returns `false` where macOS does not tell, which may be the case before version 14.2.
    func start() -> Bool {
        guard !isActive else { return true }
        let context =
            context
            ?? Unmanaged.passRetained(
                Signal { [weak self] in Task { @MainActor [weak self] in self?.changed() } }
            ).toOpaque()
        self.context = context
        var address = SoundOutput.address(kAudioHardwarePropertyProcessObjectList)
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectHasProperty(system, &address),
            AudioObjectAddPropertyListener(system, &address, Self.listener, context) == noErr
        else { return false }
        isActive = true
        follow()
        return true
    }

    func stop() {
        guard isActive, let context else { return }
        isActive = false
        var address = SoundOutput.address(kAudioHardwarePropertyProcessObjectList)
        AudioObjectRemovePropertyListener(
            AudioObjectID(kAudioObjectSystemObject), &address, Self.listener, context)
        address = SoundOutput.address(Self.running)
        for process in watched { AudioObjectRemovePropertyListener(process, &address, Self.listener, context) }
        watched = []
    }

    private func changed() {
        guard isActive else { return }
        follow()
        onChange()
    }

    /// Listens to the processes of the apps. One that is gone takes its listener with it.
    private func follow() {
        guard let context else { return }
        let processes = SoundOutput.processes(of: prefixes, known: watched) ?? []
        var address = SoundOutput.address(Self.running)
        for process in processes where !watched.contains(process) {
            AudioObjectAddPropertyListener(process, &address, Self.listener, context)
        }
        watched = Set(processes)
    }
}
