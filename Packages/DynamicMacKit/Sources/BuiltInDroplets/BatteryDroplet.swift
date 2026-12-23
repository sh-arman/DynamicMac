import CoreKit
import DesignSystem
import DropletKit
import IOKit.ps
import Observation
import SwiftUI

struct BatteryState: Equatable {
    var percent: Int
    var isCharging: Bool
    var isPluggedIn: Bool
    /// Until empty or full. `nil` while macOS is still working it out.
    var minutesLeft: Int?
    /// What macOS says about its condition, such as "Good". Not every Mac tells.
    var health: String?

    var symbol: String {
        if isPluggedIn { return "battery.100percent.bolt" }
        return switch percent {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }

    var tint: Color { isPluggedIn ? .green : percent <= 20 ? .red : .mint }

    /// Returns `nil` on a Mac without a battery.
    static func current() -> BatteryState? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
            let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        for source in sources {
            guard let values = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                values[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                let capacity = values[kIOPSCurrentCapacityKey] as? Int,
                let maximum = values[kIOPSMaxCapacityKey] as? Int,
                maximum > 0
            else { continue }
            let isCharging = values[kIOPSIsChargingKey] as? Bool ?? false
            let minutes = values[isCharging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int
            return BatteryState(
                percent: capacity * 100 / maximum, isCharging: isCharging,
                isPluggedIn: values[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue,
                minutesLeft: minutes.flatMap { $0 > 0 ? $0 : nil }, health: values[kIOPSBatteryHealthKey] as? String)
        }
        return nil
    }
}

public typealias BatterySettings = PreferenceStore<BatteryPreferences>

public nonisolated struct BatteryPreferences: Preferences {
    var announcesPower = true
    var warnsWhenLow = true

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case announcesPower = "batteryAnnouncesPower"
        case warnsWhenLow = "batteryWarnsWhenLow"
    }
}

@Observable
public final class BatteryDroplet: Droplet {
    public let info = DropletInfo(
        id: "battery", name: "Battery", symbol: "battery.75percent", summary: "Charge, time left and charging notices.",
        placement: .widget, units: 1)

    public let settings: BatterySettings
    private(set) var battery: BatteryState?
    private(set) var isRunning = false
    @ObservationIgnored private var source: CFRunLoopSource?
    @ObservationIgnored private let onNotice: (_ title: String, _ symbol: String, _ tint: Color) -> Void

    public init(
        defaults: UserDefaults, onNotice: @escaping (_ title: String, _ symbol: String, _ tint: Color) -> Void
    ) {
        settings = BatterySettings(defaults: defaults)
        self.onNotice = onNotice
    }

    public func start() {
        guard source == nil else { return }
        isRunning = true
        battery = BatteryState.current()
        // The app keeps this Droplet until it quits, so the unretained pointer stays valid.
        let context = Unmanaged.passUnretained(self).toOpaque()
        source = IOPSNotificationCreateRunLoopSource(
            { context in
                guard let context else { return }
                let droplet = Unmanaged<BatteryDroplet>.fromOpaque(context).takeUnretainedValue()
                MainActor.assumeIsolated { droplet.update(BatteryState.current()) }
            }, context)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
    }

    public func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        (source, isRunning) = (nil, false)
    }

    public func makeView() -> AnyView { AnyView(BatteryWidget(info: info, droplet: self)) }

    func update(_ new: BatteryState?) {
        let old = battery
        battery = new
        guard let old, let new else { return }
        if new.isPluggedIn != old.isPluggedIn {
            guard settings.announcesPower else { return }
            onNotice(
                new.isPluggedIn ? "Charging, \(new.percent)%" : "On battery, \(new.percent)%", new.symbol, new.tint)
        } else if settings.warnsWhenLow, !new.isPluggedIn,
            [20, 10, 5].contains(where: { old.percent > $0 && new.percent <= $0 })
        {
            onNotice("Battery low, \(new.percent)%", new.symbol, .red)
        }
    }
}

private struct BatteryWidget: View {
    let info: DropletInfo
    let droplet: BatteryDroplet

    var body: some View {
        HStack(spacing: Spacing.medium) {
            if let battery = droplet.battery {
                Ring(
                    Double(battery.percent) / 100, symbol: battery.isPluggedIn ? "bolt.fill" : "battery.75percent",
                    color: battery.tint
                )
                .frame(maxHeight: 58)
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: -2) {
                    Share(battery.percent)
                    Text(detail(battery)).font(.detail).foregroundStyle(.secondary).lineLimit(1)
                }
            } else {
                Image(systemName: "powerplug.fill").font(.title3).foregroundStyle(.secondary).frame(width: 34)
                VStack(alignment: .leading, spacing: 0) {
                    Text(droplet.isRunning ? "Power adapter" : "Battery").font(.cardTitle)
                    Text(droplet.isRunning ? "This Mac has no battery" : "Not read yet").font(.detail).foregroundStyle(
                        .secondary
                    ).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func detail(_ battery: BatteryState) -> String {
        guard let minutes = battery.minutesLeft else {
            return battery.isCharging ? "Charging" : battery.isPluggedIn ? "Plugged in" : "On battery"
        }
        let time = Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
        return battery.isCharging ? "\(time) until full" : "\(time) left"
    }
}

/// "83%", with a quiet percent sign.
struct Share: View {
    private let percent: Int?

    init(_ percent: Int?) { self.percent = percent }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text(percent.map(String.init) ?? "–").font(.system(size: 18, weight: .semibold)).monospacedDigit()
                .contentTransition(.numericText())
            Text(verbatim: "%").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .fixedSize()
    }
}
