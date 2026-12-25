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
    /// macOS has stopped charging, because it is full.
    var isCharged = false

    enum Power { case charging, full, pluggedIn, onBattery }

    /// macOS can also hold the charge while the Mac is plugged in, to spare the battery.
    var power: Power {
        guard isPluggedIn else { return .onBattery }
        return isCharging ? .charging : isCharged || percent >= 100 ? .full : .pluggedIn
    }

    var symbol: String {
        switch power {
        case .charging: "battery.100percent.bolt"
        case .full: "battery.100percent"
        case .pluggedIn: "powerplug.fill"
        case .onBattery:
            switch percent {
            case ..<13: "battery.0percent"
            case ..<38: "battery.25percent"
            case ..<63: "battery.50percent"
            case ..<88: "battery.75percent"
            default: "battery.100percent"
            }
        }
    }

    var title: String {
        switch power {
        case .charging: "Charging"
        case .full: "Fully charged"
        case .pluggedIn: "Plugged in"
        case .onBattery: "On battery"
        }
    }

    /// The time, where macOS knows it.
    var detail: String {
        guard let minutesLeft, power == .charging || power == .onBattery else { return title }
        let time = Duration.seconds(minutesLeft * 60).formatted(.units(allowed: [.hours, .minutes], width: .narrow))
        return power == .charging ? "\(time) until full" : "\(time) left"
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
                minutesLeft: minutes.flatMap { $0 > 0 ? $0 : nil }, health: values[kIOPSBatteryHealthKey] as? String,
                isCharged: values[kIOPSIsChargedKey] as? Bool ?? false)
        }
        return nil
    }
}

/// The one place that reads the battery. macOS says when something changes, so nobody has to keep asking.
@Observable
public final class BatteryMonitor {
    var battery: BatteryState?
    /// Takes the changes instead, because it compares them with what was before.
    @ObservationIgnored var onChange: ((BatteryState?) -> Void)?
    @ObservationIgnored private var users = 0
    @ObservationIgnored private var source: CFRunLoopSource?
    @ObservationIgnored private let read: () -> BatteryState?

    public convenience init() { self.init(read: BatteryState.current) }

    init(read: @escaping () -> BatteryState?) { self.read = read }

    func start() {
        users += 1
        guard users == 1 else { return }
        battery = read()
        // Whoever started it holds it until `stop`, which removes the source, so the unretained pointer stays valid.
        let context = Unmanaged.passUnretained(self).toOpaque()
        source = IOPSNotificationCreateRunLoopSource(
            { context in
                guard let context else { return }
                let monitor = Unmanaged<BatteryMonitor>.fromOpaque(context).takeUnretainedValue()
                MainActor.assumeIsolated { monitor.update() }
            }, context)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
    }

    func stop() {
        guard users > 0 else { return }
        users -= 1
        guard users == 0, let source else { return }
        CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        self.source = nil
    }

    /// Keeps it current for as long as someone looks.
    func watch() async {
        start()
        defer { stop() }
        await Task.waitForCancellation()
    }

    private func update() {
        let new = read()
        if let onChange { onChange(new) } else if new != battery { battery = new }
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
        placement: .widget, units: 2)

    public let settings: BatterySettings
    var battery: BatteryState? { monitor.battery }
    private(set) var isRunning = false
    @ObservationIgnored private let monitor: BatteryMonitor
    @ObservationIgnored private let onNotice: (_ title: String, _ symbol: String, _ tint: Color) -> Void

    public init(
        defaults: UserDefaults, monitor: BatteryMonitor = BatteryMonitor(),
        onNotice: @escaping (_ title: String, _ symbol: String, _ tint: Color) -> Void
    ) {
        self.monitor = monitor
        settings = BatterySettings(defaults: defaults)
        self.onNotice = onNotice
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        monitor.onChange = { [weak self] in self?.update($0) }
        monitor.start()
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        monitor.onChange = nil
        monitor.stop()
    }

    public func makeView() -> AnyView { AnyView(BatteryWidget(info: info, droplet: self)) }

    func update(_ new: BatteryState?) {
        let old = battery
        guard new != old else { return }
        monitor.battery = new
        guard let old, let new else { return }
        if new.isPluggedIn != old.isPluggedIn {
            guard settings.announcesPower else { return }
            onNotice(
                "\(new.title), \(new.percent)%", new.symbol, new.tint)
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
                Ring(Double(battery.percent) / 100, symbol: battery.symbol, color: battery.tint)
                    .frame(maxHeight: 58)
                    .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .leading, spacing: -2) {
                    Share(battery.percent)
                    Text(battery.detail).font(.detail).foregroundStyle(.secondary).lineLimit(1)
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
}

/// "83%", with a quiet percent sign.
struct Share: View {
    private let percent: Int?

    init(_ percent: Int?) { self.percent = percent }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text(percent.map(String.init) ?? "–").font(.system(size: 18, weight: .semibold)).monospacedDigit()
                .contentTransition(.numericText())
            if percent != nil {
                Text(verbatim: "%").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .fixedSize()
    }
}
