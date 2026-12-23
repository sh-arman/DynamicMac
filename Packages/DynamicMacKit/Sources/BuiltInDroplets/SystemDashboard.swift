import DesignSystem
import Foundation
import SwiftUI

/// Everything about the Mac that the island card has no room for.
public struct SystemDashboard: View {
    private let droplet: SystemDroplet
    @State private var battery: BatteryState?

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
                    power
                    rest
                }
            }
            .padding(Spacing.large)
        }
        .scrollIndicators(.never)
        .task {
            while !Task.isCancelled {
                battery = BatteryState.current()
                try? await Task.sleep(for: .seconds(30))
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
                Row("Condition", battery.health)
            } else {
                Row("Power", "Power adapter")
            }
        }
    }

    private var rest: some View {
        Card("Heat and graphics", symbol: "thermometer.medium", color: .red) {
            Text(Self.title(droplet.heat))
        } content: {
            Row("Heat level", Self.explanation(droplet.heat), color: droplet.heat == .nominal ? .green : .orange)
            Row("Graphics", nil)
            Text("Apple offers apps no way to read graphics use, degrees or what other apps use.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func graph(_ values: [Double], _ color: Color) -> some View {
        Sparkline(values, capacity: max(values.count, SystemDroplet.shortCapacity), color: color).frame(height: 56)
            .overlay(alignment: .bottomLeading) {
                Text("Last \(Self.span(of: values.count, every: droplet.interval))").font(.caption2)
                    .foregroundStyle(.tertiary)
            }
    }

    // MARK: Text

    static func span(of count: Int, every seconds: Int) -> String {
        let total = count * seconds
        return total < 120 ? "\(total) seconds" : "\(total / 60) minutes"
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
