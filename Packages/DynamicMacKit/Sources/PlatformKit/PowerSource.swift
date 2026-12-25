import CoreGraphics
import Foundation
import IOKit.ps

/// Tells when the Mac is plugged in or unplugged. Lives as long as the app.
@MainActor
public final class PowerSource {
    private let onChange: @MainActor () -> Void

    public init(onChange: @escaping @MainActor () -> Void) {
        self.onChange = onChange
        // This object is never freed, because macOS keeps the pointer.
        let context = Unmanaged.passRetained(self).toOpaque()
        let source = IOPSCreateLimitedPowerNotification(
            { context in
                guard let context else { return }
                let source = Unmanaged<PowerSource>.fromOpaque(context).takeUnretainedValue()
                MainActor.assumeIsolated { source.onChange() }
            }, context)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
    }

    public static var isBattery: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return false }
        return IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? == kIOPSBatteryPowerValue
    }

    /// The seconds since anyone moved the pointer or pressed a key. macOS tells only the time, not what it was.
    public static var secondsWithoutInput: Double {
        CGEventSource.secondsSinceLastEventType(
            .combinedSessionState, eventType: CGEventType(rawValue: ~0) ?? .mouseMoved)
    }
}
