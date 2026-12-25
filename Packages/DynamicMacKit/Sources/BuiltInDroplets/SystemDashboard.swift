import AppKit
import DesignSystem
import Foundation
import SwiftUI

/// Everything about the Mac that the island card has no room for.
public struct SystemDashboard: View {
    private let droplet: SystemDroplet
    @State private var battery: BatteryState?
    @State private var apps: [SystemReadings.AppUse]?

    public init(droplet: SystemDroplet) { self.droplet = droplet }

    public var body: some View {
        ScrollView {
            Grid(horizontalSpacing: Spacing.medium, verticalSpacing: Spacing.medium) {
                GridRow {
                    processor
                    memory
                }
                GridRow {
                    network
                    disk
                }
                GridRow {
                    busiest.gridCellColumns(2)
                }
                GridRow {
                    power
                    rest
                }
            }
            .padding([.horizontal, .bottom], Spacing.large)
        }
        .scrollIndicators(.never)
        // Read only while someone can see this page.
        .whileVisible { await droplet.watch(everything: true) }
        .whileVisible(id: droplet.interval) { await watchApps() }
        .whileVisible {
            while !Task.isCancelled {
                battery = BatteryState.current()
                try? await Task.sleep(for: .seconds(60), tolerance: .seconds(10))
            }
        }
    }

    private func watchApps() async {
        func read() async -> (use: [pid_t: SystemReadings.Use], date: ContinuousClock.Instant) {
            let ids = NSWorkspace.shared.runningApplications.map(\.processIdentifier)
            return (await SystemReadings.use(of: ids), .now)
        }
        var last = await read()
        while !Task.isCancelled {
            // The first numbers come soon, the next ones at the slower pace of a list.
            let pause = apps == nil ? 2 : max(droplet.interval, 5)
            try? await Task.sleep(for: .seconds(pause), tolerance: .milliseconds(500))
            guard !Task.isCancelled else { return }
            let new = await read()
            guard !Task.isCancelled else { return }
            let seconds = last.date.duration(to: new.date) / .seconds(1)
            let all = new.use.compactMap { id, use in
                last.use[id].map {
                    SystemReadings.AppUse(
                        id: id, processor: max(use.seconds - $0.seconds, 0) / seconds, memory: use.memory)
                }
            }
            .sorted { ($1.processor, $0.id) < ($0.processor, $1.id) }
            // Names take time, so only the ones on the screen are asked for.
            apps = Self.listed(all).map { use in
                var use = use
                let app = NSRunningApplication(processIdentifier: use.id)
                (use.name, use.bundleID) = (
                    Self.name(app?.localizedName, app?.bundleURL ?? app?.executableURL), app?.bundleIdentifier
                )
                return use
            }
            last = new
        }
    }

    private var busiest: some View {
        Card("Busiest apps", symbol: "app.badge", color: .indigo) {
            EmptyView()
        } content: {
            if let apps, !apps.isEmpty {
                ForEach(Self.listed(apps)) { app in
                    HStack(spacing: Spacing.small) {
                        Group { if let id = app.bundleID { AppIcon(bundleID: id) } }.frame(width: 18, height: 18)
                        Text(app.name).lineLimit(1)
                        Spacer(minLength: Spacing.small)
                        Text(Self.memory(app.memory)).foregroundStyle(.secondary).frame(width: 90, alignment: .trailing)
                        Text(SystemDroplet.percent(app.processor)).frame(width: 56, alignment: .trailing)
                    }
                    .font(.detail).monospacedDigit()
                }
                Text("100% is one whole core. Helper processes, such as browser tabs, are not included.")
                    .font(.caption).foregroundStyle(.secondary)
            } else {
                Text(apps == nil ? "Measuring…" : "Not available").font(.detail).foregroundStyle(.secondary)
            }
        }
    }

    private var history: ArraySlice<SystemDroplet.Sample> { droplet.history[...] }

    private var processor: some View {
        Card("Processor", symbol: "cpu", color: .orange) {
            Text(droplet.current?.processor.map(SystemDroplet.percent) ?? "–")
        } content: {
            graph(SystemPreferences.Value.processor.line(history), .orange)
            Row("Cores", "\(ProcessInfo.processInfo.activeProcessorCount)")
            Row("Running for", Self.uptime)
        }
    }

    private var memory: some View {
        Card("Memory", symbol: "memorychip", color: .purple) {
            Text(droplet.memory.map { SystemDroplet.percent($0.share) } ?? "–")
        } content: {
            graph(SystemPreferences.Value.memory.line(history), .purple)
            Row("Used", droplet.memory.map { Self.memory($0.used) })
            Row("Available", droplet.memory.map { "\(Self.memory($0.available)) of \(Self.memory($0.total))" })
            Row("Pressure", Self.title(droplet.pressure), color: droplet.pressure == .normal ? .green : .orange)
        }
    }

    private var network: some View {
        Card("Network", symbol: "network", color: .cyan) {
            Text(droplet.current?.network.map { SystemDroplet.speed($0.incoming) } ?? "–")
        } content: {
            graph(SystemPreferences.Value.network.line(history), .cyan)
            Row("Download", droplet.current?.network.map { SystemDroplet.speed($0.incoming) })
            Row("Upload", droplet.current?.network.map { SystemDroplet.speed($0.outgoing) })
        }
    }

    private var disk: some View {
        Card("Disk", symbol: "internaldrive", color: .blue) {
            Text(droplet.space.map { SystemDroplet.percent($0.share) } ?? "–")
        } content: {
            graph(
                SystemPreferences.Value.scaled(history.compactMap { $0.disk.map { $0.incoming + $0.outgoing } }), .blue)
            Row("Read", droplet.current?.disk.map { SystemDroplet.speed($0.incoming) })
            Row("Write", droplet.current?.disk.map { SystemDroplet.speed($0.outgoing) })
            Row("Free", droplet.space.map { "\(Self.file($0.available)) of \(Self.file($0.total))" })
        }
    }

    private var power: some View {
        Card("Battery", symbol: "battery.75percent", color: .green) {
            Text(battery.map { "\($0.percent)%" } ?? "None")
        } content: {
            if let battery {
                Row("Power", battery.isCharging ? "Charging" : battery.isPluggedIn ? "Plugged in" : "On battery")
                if let minutes = battery.minutesLeft {
                    Row(
                        battery.isCharging ? "Full in" : "Lasts",
                        Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .narrow)))
                }
                Row("Condition", battery.health)
            } else {
                Row("Power", "Power adapter")
            }
            Row("Low Power Mode", ProcessInfo.processInfo.isLowPowerModeEnabled ? "On" : "Off")
        }
    }

    private var rest: some View {
        Card("Heat and graphics", symbol: "thermometer.medium", color: .red) {
            Text(Self.title(droplet.heat))
        } content: {
            Row("Heat level", Self.explanation(droplet.heat), color: droplet.heat == .nominal ? .green : .orange)
            Row("Graphics", nil)
            Text("Apple offers apps no way to read graphics use or temperatures in degrees.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func graph(_ values: [Double], _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: Spacing.hair) {
            Sparkline(values, capacity: max(values.count, SystemDroplet.shortCapacity), color: color).frame(height: 56)
            Text(values.count > 1 ? "Last \(Self.text(for: droplet.span))" : " ")
                .font(.caption2).foregroundStyle(.tertiary)
        }
    }

    // MARK: Text

    static func text(for seconds: TimeInterval) -> String {
        seconds < 120 ? "\(Int(seconds.rounded())) seconds" : "\(Int(seconds / 60)) minutes"
    }

    /// Some helpers have an empty name. Then the file says which app it is.
    static func name(_ name: String?, _ file: URL?) -> String {
        if let name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return name }
        return file?.deletingPathExtension().lastPathComponent ?? "Unknown"
    }

    /// The five busiest, and always this app, so that nobody has to wonder what it costs.
    static func listed(_ apps: [SystemReadings.AppUse]) -> [SystemReadings.AppUse] {
        let own = ProcessInfo.processInfo.processIdentifier
        return apps.prefix(5) + apps.dropFirst(5).filter { $0.id == own }
    }

    private static func memory(_ bytes: UInt64) -> String {
        Int64(clamping: bytes).formatted(.byteCount(style: .memory))
    }
    private static func file(_ bytes: Int64) -> String { bytes.formatted(.byteCount(style: .file)) }

    private static var uptime: String {
        Duration.seconds(ProcessInfo.processInfo.systemUptime)
            .formatted(.units(allowed: [.days, .hours, .minutes], width: .wide, maximumUnitCount: 2))
    }

    private static func title(_ pressure: SystemDroplet.Pressure) -> String {
        switch pressure {
        case .normal: "Normal"
        case .warning: "High"
        case .critical: "Critical"
        }
    }

    private static func title(_ heat: ProcessInfo.ThermalState) -> String {
        switch heat {
        case .nominal: "Normal"
        case .fair: "Warm"
        case .serious: "Hot"
        case .critical: "Too hot"
        @unknown default: "–"
        }
    }

    private static func explanation(_ heat: ProcessInfo.ThermalState) -> String {
        switch heat {
        case .nominal: "Full speed"
        case .fair: "Slightly raised"
        case .serious, .critical: "macOS slows down"
        @unknown default: "Not available"
        }
    }
}

private struct Card<Value: View, Content: View>: View {
    private let title: String
    private let symbol: String
    private let color: Color
    private let value: Value
    private let content: Content

    init(
        _ title: String, symbol: String, color: Color, @ViewBuilder value: () -> Value,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.symbol = symbol
        self.color = color
        self.value = value()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.snug) {
            HStack(spacing: Spacing.snug) {
                Image(systemName: symbol).foregroundStyle(color).accessibilityHidden(true)
                Text(title).font(.cardTitle)
                Spacer(minLength: Spacing.small)
                value.font(.system(size: 18, weight: .semibold)).monospacedDigit().lineLimit(1)
            }
            content
            Spacer(minLength: 0)
        }
        .padding(Spacing.card)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface(radius: Radius.widget)
        .accessibilityElement(children: .combine)
    }
}

/// What macOS does not tell is said so, and not guessed.
private struct Row: View {
    private let title: String
    private let value: String?
    private let color: Color?

    init(_ title: String, _ value: String?, color: Color? = nil) {
        self.title = title
        self.value = value
        self.color = color
    }

    var body: some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: Spacing.small)
            if let color, value != nil { Circle().fill(color).frame(width: 7, height: 7).accessibilityHidden(true) }
            Text(value ?? "Not available").monospacedDigit().lineLimit(1)
                .foregroundStyle(value == nil ? .secondary : .primary)
        }
        .font(.detail)
    }
}

/// What this app itself takes, for the page about performance.
public struct OwnUseRow: View {
    @State private var text = "Measuring…"

    public init() {}

    public var body: some View {
        LabeledContent("Processor and memory") { Text(text).monospacedDigit() }
            .whileVisible {
                var (last, date) = (SystemReadings.use(of: getpid()), ContinuousClock.now)
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(3))
                    let (new, now) = (SystemReadings.use(of: getpid()), ContinuousClock.now)
                    guard !Task.isCancelled, let old = last, let new else { return }
                    let share = (new.seconds - old.seconds) / (date.duration(to: now) / .seconds(1))
                    let memory = Int64(clamping: new.memory).formatted(.byteCount(style: .memory))
                    text = "\((share * 100).formatted(.number.precision(.fractionLength(1))))%, \(memory)"
                    (last, date) = (new, now)
                }
            }
    }
}
