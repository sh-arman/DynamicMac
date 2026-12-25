import CoreKit
import DesignSystem
import DropletKit
import Foundation
import Observation
import SwiftUI

public typealias SystemSettings = PreferenceStore<SystemPreferences>

public nonisolated struct SystemPreferences: Preferences {
    /// What the graph of the card, or the place beside the notch, shows.
    public enum Value: String, CaseIterable, Codable, Sendable {
        case processor, memory, network

        var title: String {
            switch self {
            case .processor: "Processor"
            case .memory: "Memory"
            case .network: "Network"
            }
        }
    }

    static let intervals = [1, 2, 3, 5, 10]
    static let spaces = [5, 10, 20, 50]

    /// Seconds between two looks.
    var interval = 3
    var graph = Value.processor
    /// `nil` shows nothing beside the notch.
    var besideNotch: Value?
    var warnsAboutHeat = true
    var warnsAboutMemory = true
    var warnsAboutSpace = true
    /// In gigabytes.
    var leastSpace = 10
    var warnsAboutProcessor = false

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case interval = "systemInterval"
        case graph = "systemGraph"
        case besideNotch = "systemBesideNotch"
        case warnsAboutHeat = "systemWarnsHeat"
        case warnsAboutMemory = "systemWarnsMemory"
        case warnsAboutSpace = "systemWarnsSpace"
        case leastSpace = "systemLeastSpace"
        case warnsAboutProcessor = "systemWarnsProcessor"
    }
}

/// Watches the Mac: processor, memory, disk, network and heat.
@Observable
public final class SystemDroplet: Droplet {
    public let info = DropletInfo(
        id: "system", name: "System", symbol: "gauge.with.dots.needle.33percent",
        summary: "How busy the processor, memory, disk and network are.", placement: .widget, wideUnits: 3)

    public let settings: SystemSettings
    @ObservationIgnored let power: BatteryMonitor

    /// macOS only says when this changes. Until then all is well, as far as anyone knows.
    enum Pressure: Equatable { case normal, warning, critical }

    /// The values of one look. What macOS did not tell is `nil`.
    struct Sample: Equatable {
        var processor: Double?
        var memory: Double?
        var network: SystemReadings.Rate?
        var disk: SystemReadings.Rate?
        var date = Date.now
    }

    static let capacity = 200
    /// How many of them fit on the card.
    static let shortCapacity = 40

    /// The newest last. Kept only while the app runs.
    private(set) var history: [Sample] = []
    private(set) var memory: SystemReadings.Memory?
    private(set) var space: SystemReadings.Space?
    private(set) var pressure = Pressure.normal
    private(set) var heat = ProcessInfo.ThermalState.nominal
    @ObservationIgnored private var last: Counters?
    @ObservationIgnored private var alarms = Alarms()
    @ObservationIgnored private var task: Task<Void, Never>?
    /// How many cards and pages show the numbers now.
    @ObservationIgnored private var watchers = 0
    /// How many of them show the disk too.
    @ObservationIgnored private var diskWatchers = 0
    @ObservationIgnored private var lastDisk: (traffic: SystemReadings.Traffic, date: ContinuousClock.Instant)?
    @ObservationIgnored private var diskRate: SystemReadings.Rate?
    @ObservationIgnored private var heatObserver: (any NSObjectProtocol)?
    @ObservationIgnored private var pace = Pace.full
    @ObservationIgnored private var isObserving = false
    @ObservationIgnored private var pressureSource: (any DispatchSourceMemoryPressure)?
    @ObservationIgnored private var spaceCheckedAt = Date.distantPast
    @ObservationIgnored private let onNotice: (_ title: String, _ symbol: String, _ tint: Color) -> Void
    @ObservationIgnored private let open: () -> Void
    @ObservationIgnored private let tool: SystemTool?

    private struct Counters {
        var ticks: SystemReadings.Ticks?
        var network: SystemReadings.Interfaces?
        var date: ContinuousClock.Instant
        /// Whether there was an earlier look to compare with.
        var hasRate = false
    }

    public init(
        defaults: UserDefaults, power: BatteryMonitor = BatteryMonitor(), tool: SystemTool? = nil,
        onNotice: @escaping (_ title: String, _ symbol: String, _ tint: Color) -> Void = { _, _, _ in },
        open: @escaping () -> Void = {}
    ) {
        settings = SystemSettings(defaults: defaults)
        self.onNotice = onNotice
        self.open = open
        self.tool = tool
        self.power = power
    }

    var current: Sample? { history.last }

    /// How far back the graphs go. The pace changes, so counting the values would not tell.
    var span: TimeInterval { history.last?.date.timeIntervalSince(history.first?.date ?? .now) ?? 0 }

    public var status: CompactStatus? {
        guard let value = settings.besideNotch, let current else { return nil }
        switch value {
        case .processor:
            return current.processor.map { CompactStatus(symbol: "cpu", text: Self.percent($0), tint: .orange) }
        case .memory:
            return current.memory.map { CompactStatus(symbol: "memorychip", text: Self.percent($0), tint: .purple) }
        case .network:
            return current.network.map {
                CompactStatus(symbol: "arrow.down", text: Self.speed($0.incoming), tint: .cyan)
            }
        }
    }

    public func start() {
        guard task == nil else { return }
        watchPressure()
        watchHeat()
        run()
        observeSettings()
    }

    /// Another setting can be the reason to start reading.
    private func observeSettings() {
        guard !isObserving else { return }
        isObserving = true
        withObservationTracking {
            _ = settings.values
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.isObserving = false
                guard self.task != nil else { return }
                self.run()
                self.observeSettings()
            }
        }
    }

    private func run() {
        task?.cancel()
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.checkSpace()
                guard self?.isNeeded == true else {
                    try? await Task.sleep(for: .seconds(600), tolerance: .seconds(60))
                    continue
                }
                self?.sample()
                // The first look has nothing to compare with, so the second one comes sooner.
                let pause: Duration = self?.last?.hasRate == false ? .milliseconds(500) : .seconds(self?.interval ?? 10)
                try? await Task.sleep(for: pause, tolerance: pause / 6)
            }
        }
    }

    public func stop() {
        task?.cancel()
        pressureSource?.cancel()
        if let heatObserver { NotificationCenter.default.removeObserver(heatObserver) }
        heatObserver = nil
        (lastDisk, diskRate) = (nil, nil)
        (task, pressureSource, last, memory, space) = (nil, nil, nil, nil, nil)
        (history, pressure, spaceCheckedAt) = ([], .normal, .distantPast)
        alarms = Alarms()
    }

    public func setAwake(_ isAwake: Bool) { if isAwake { start() } else { stop() } }

    public func makeView() -> AnyView { AnyView(SystemWidget(info: info, droplet: self, open: open, tool: tool)) }

    var interval: Int {
        let chosen = max(settings.interval, 1)
        return pace.pick(chosen, easy: max(chosen, 5), saving: chosen * 2)
    }

    public func setPace(_ pace: Pace) { self.pace = pace }

    /// Without anyone who looks there is nothing to read. macOS reports heat and memory pressure by itself.
    var isNeeded: Bool { watchers > 0 || settings.besideNotch != nil || settings.warnsAboutProcessor }

    /// Reads at the chosen pace for as long as someone looks.
    /// - Parameter everything: Whether the disk is shown too.
    func watch(everything: Bool = false) async {
        watchers += 1
        diskWatchers += everything ? 1 : 0
        defer {
            watchers -= 1
            diskWatchers -= everything ? 1 : 0
        }
        if watchers == 1, task != nil { run() }
        await Task.waitForCancellation()
    }

    private func watchPressure() {
        let source = DispatchSource.makeMemoryPressureSource(eventMask: .all, queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let event = self.pressureSource?.data else { return }
                self.pressure = event.contains(.critical) ? .critical : event.contains(.warning) ? .warning : .normal
                self.warn()
            }
        }
        source.activate()
        pressureSource = source
    }

    private func watchHeat() {
        heat = ProcessInfo.processInfo.thermalState
        heatObserver = NotificationCenter.default.addObserver(
            forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.heat = ProcessInfo.processInfo.thermalState
                self?.warn()
            }
        }
    }

    /// The disk changes less often than the rest and takes longer to ask, so every fourth look is enough.
    private func readDisk() {
        guard diskWatchers > 0 else {
            (lastDisk, diskRate) = (nil, nil)
            return
        }
        let now = ContinuousClock.now
        let age = lastDisk.map { $0.date.duration(to: now) / .seconds(1) }
        if diskRate != nil, let age, age < Double(interval) * 3.5 { return }
        guard let new = SystemReadings.disk() else {
            (lastDisk, diskRate) = (nil, nil)
            return
        }
        if let lastDisk, let age { diskRate = new.rate(since: lastDisk.traffic, seconds: age) }
        lastDisk = (new, now)
    }

    func sample() {
        // Right after another look there is nothing to compare.
        if let last, last.date.duration(to: .now) < .milliseconds(200) { return }
        let now = ContinuousClock.now
        // A graph with a long gap in it would show two times as one.
        if let last, last.date.duration(to: now) > .seconds(60) { (self.last, history) = (nil, []) }
        var new = Counters(ticks: SystemReadings.ticks(), network: SystemReadings.network(), date: now)
        readDisk()
        let memory = SystemReadings.memory()
        if memory != self.memory { self.memory = memory }
        if let last {
            new.hasRate = true
            let seconds = last.date.duration(to: new.date) / .seconds(1)
            add(
                Sample(
                    processor: last.ticks.flatMap { new.ticks?.share(since: $0) }, memory: memory?.share,
                    network: last.network.flatMap { new.network?.rate(since: $0, seconds: seconds) },
                    disk: diskRate))
        }
        last = new
    }

    func add(_ sample: Sample) {
        history = Array((history + [sample]).suffix(Self.capacity))
        warn()
    }

    /// Space changes slowly, and asking for it is slow too.
    private func checkSpace() async {
        // A card shows it, and otherwise only the warning needs it.
        guard isNeeded || settings.warnsAboutSpace, spaceCheckedAt.timeIntervalSinceNow < -60 else { return }
        spaceCheckedAt = .now
        let space = await SystemReadings.space()
        guard task != nil else { return }
        if space != self.space { self.space = space }
        warn()
    }

    // MARK: Warnings

    /// Each warning comes once, and again only after things were fine in between.
    struct Alarms {
        private var active: Set<String> = []

        /// Whether to warn now.
        mutating func update(_ name: String, isBad: Bool, isFine: Bool) -> Bool {
            if isBad { return active.insert(name).inserted }
            if isFine { active.remove(name) }
            return false
        }
    }

    private func warn() {
        if settings.warnsAboutHeat,
            alarms.update("heat", isBad: heat == .serious || heat == .critical, isFine: heat == .nominal)
        {
            onNotice("This Mac is hot and slows down", "thermometer.high", .red)
        }
        if settings.warnsAboutMemory,
            alarms.update("memory", isBad: pressure == .critical, isFine: pressure == .normal)
        {
            onNotice("Memory is running out", "memorychip", .red)
        }
        if settings.warnsAboutSpace, let space {
            let least = Int64(settings.leastSpace) * 1_000_000_000
            if alarms.update("space", isBad: space.available < least, isFine: space.available > least * 5 / 4) {
                let left = space.available.formatted(.byteCount(style: .file))
                onNotice("Only \(left) left on the disk", "internaldrive.fill", .orange)
            }
        }
        if settings.warnsAboutProcessor {
            // Busy for a whole minute. A short peak is normal.
            let count = max(60 / interval, 2)
            let minute = history.suffix(count).compactMap(\.processor)
            let isBad = minute.count == count && minute.allSatisfy { $0 > 0.9 }
            if alarms.update("processor", isBad: isBad, isFine: (minute.last ?? 0) < 0.7) {
                onNotice("The processor has been busy for a minute", "cpu", .orange)
            }
        }
    }

    // MARK: Text

    static func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }

    /// "1.2 MB/s". Below a kilobyte nothing worth telling happens.
    static func speed(_ bytes: Double) -> String {
        guard bytes.isFinite, bytes >= 1000 else { return "0 KB/s" }
        return Int64(min(bytes, 1e15)).formatted(.byteCount(style: .decimal)) + "/s"
    }
}

extension SystemPreferences.Value {
    var color: Color {
        switch self {
        case .processor: .orange
        case .memory: .purple
        case .network: .cyan
        }
    }

    /// From 0 to 1. A speed has no upper end, so its graph is measured against the fastest moment in it.
    @MainActor func line(_ history: ArraySlice<SystemDroplet.Sample>) -> [Double] {
        switch self {
        case .processor: history.compactMap(\.processor)
        case .memory: history.compactMap(\.memory)
        case .network: Self.scaled(history.compactMap { $0.network.map { $0.incoming + $0.outgoing } })
        }
    }

    static func scaled(_ values: [Double]) -> [Double] {
        // Otherwise a few bytes in the background would look like a storm.
        let top = max(values.max() ?? 0, 100_000)
        return values.map { $0 / top }
    }
}

/// Something another module does inside the system card: a round button beside the rings and, while it is active, a
/// panel in place of the graph and a button at the top to close it.
public struct SystemTool {
    let name: String
    /// One word below the name.
    let detail: String
    let button: AnyView
    let panel: AnyView
    let close: AnyView
    let isActive: () -> Bool

    public init(
        name: String, detail: String, button: some View, panel: some View, close: some View,
        isActive: @escaping () -> Bool
    ) {
        (self.name, self.detail, self.isActive) = (name, detail, isActive)
        (self.button, self.panel, self.close) = (AnyView(button), AnyView(panel), AnyView(close))
    }
}

private struct SystemWidget: View {
    let info: DropletInfo
    let droplet: SystemDroplet
    let open: () -> Void
    let tool: SystemTool?

    /// Texts beside the rings in one row, only the numbers beside them, texts below them, or only the numbers below.
    private enum Room {
        case wide, tight, narrow, small

        init(width: CGFloat) {
            self = width >= 380 ? .wide : width >= 310 ? .tight : width >= 185 ? .narrow : .small
        }

        var isFlat: Bool { self == .wide || self == .tight }
        var hasNotes: Bool { self == .wide || self == .narrow }

        var ring: CGFloat {
            switch self {
            case .wide: 40
            case .tight, .narrow: 34
            case .small: 28
            }
        }
    }

    private static let value = Font.system(size: 12, weight: .semibold)
    private static let note = Font.system(size: 10.5, weight: .medium)

    var body: some View {
        // Only the layout that fits is there. Trying several would measure all of them again for each new number.
        GeometryReader { proxy in
            let room = Room(width: proxy.size.width)
            Group { if room.isFlat { flat(room) } else { content(room) } }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .whileVisible { await droplet.watch() }
        .whileVisible { await droplet.power.watch() }
    }

    /// The graph beside the title and everything else in one row.
    private func flat(_ room: Room) -> some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            header { graph(room).frame(maxWidth: .infinity).frame(height: 16).padding(.leading, Spacing.medium) }
            HStack(spacing: Spacing.medium) {
                gauges(room).opacity(tool?.isActive() == true ? 0 : 1)
                cleaner(room)
            }
            .frame(maxHeight: .infinity)
            .overlay {
                // In place of the three rings, so that the button stays where it was clicked.
                if let tool, tool.isActive() {
                    GeometryReader { proxy in
                        tool.panel.frame(
                            width: (proxy.size.width + Spacing.medium) * 0.75 - Spacing.medium,
                            height: proxy.size.height)
                    }
                }
            }
        }
    }

    private func content(_ room: Room) -> some View {
        VStack(alignment: .leading, spacing: Spacing.snug) {
            header { EmptyView() }
            HStack(alignment: .top, spacing: Spacing.tiny) {
                gauges(room)
                cleaner(room)
            }
            if let tool, tool.isActive() { tool.panel } else { graph(room) }
        }
    }

    private func header(@ViewBuilder graph: () -> some View) -> some View {
        WidgetHeader(info: info, open: ("Open System Monitor", open)) {
            graph()
            tool?.close
        }
    }

    @ViewBuilder private func gauges(_ room: Room) -> some View {
        let battery = droplet.power.battery
        gauge(
            "Battery", battery.map { Double($0.percent) / 100 }, symbol: battery?.symbol ?? "powerplug.fill",
            color: battery?.tint ?? .gray, room: room, detail: battery?.detail ?? "No battery")
        gauge(
            "CPU", droplet.current?.processor, symbol: "cpu", color: .orange, room: room,
            detail: "\(ProcessInfo.processInfo.activeProcessorCount) cores")
        gauge(
            "Memory", droplet.memory?.share, symbol: "memorychip", color: .purple, room: room,
            detail: droplet.memory.map(Self.describe) ?? "")
    }

    @ViewBuilder private func cleaner(_ room: Room) -> some View {
        if let tool {
            place(room) {
                tool.button
            } texts: {
                // The button says it by itself.
                Group {
                    Text(tool.name).font(room == .wide ? .cardTitle : Self.value)
                    if room.hasNotes { Text(tool.detail).font(Self.note).foregroundStyle(.secondary) }
                }
                .accessibilityHidden(true)
            }
        }
    }

    private func gauge(
        _ name: String, _ value: Double?, symbol: String, color: Color, room: Room, detail: String
    ) -> some View {
        let share = value.map(SystemDroplet.percent) ?? "–"
        return place(room) {
            Ring(value ?? 0, symbol: symbol, color: color)
        } texts: {
            if room == .wide {
                Share(value.map { Int(($0 * 100).rounded()) })
            } else {
                Text(share).font(Self.value).monospacedDigit()
            }
            if room.hasNotes { Text(name).font(Self.note).foregroundStyle(.secondary) }
        }
        .help("\(name): \(share), \(detail)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue("\(share), \(detail)")
    }

    /// The same frame for all four, so that they stand in line.
    @ViewBuilder private func place(
        _ room: Room, @ViewBuilder circle: () -> some View, @ViewBuilder texts: () -> some View
    ) -> some View {
        let circle = circle().frame(width: room.ring, height: room.ring)
        if room.isFlat {
            HStack(spacing: room == .wide ? Spacing.small : Spacing.snug) {
                circle
                VStack(alignment: .leading, spacing: -1) { texts() }
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(spacing: Spacing.hair) {
                circle
                // The panel of the tool needs the room.
                if tool?.isActive() != true { VStack(spacing: -1) { texts() } }
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            // Otherwise the texts would shrink to give the graph more height.
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
        }
    }

    private func graph(_ room: Room) -> some View {
        let graph = droplet.settings.graph
        var line = graph.line(droplet.history.suffix(SystemDroplet.shortCapacity))
        if graph == .processor {
            // A calm processor would be a flat line in so little height.
            let top = max(line.max() ?? 0, 0.3)
            line = line.map { $0 / top }
        }
        return HStack(spacing: Spacing.small) {
            // Until it is full, the line spreads over the whole width.
            Sparkline(line, capacity: line.count, color: graph.color)
            if graph == .network, room == .wide, let network = droplet.current?.network {
                Text("↓ \(SystemDroplet.speed(network.incoming))  ↑ \(SystemDroplet.speed(network.outgoing))")
                    .font(Self.note).monospacedDigit().foregroundStyle(.secondary).fixedSize()
            }
        }
        .frame(maxHeight: .infinity)
        .help("\(graph.title) over the last moments")
    }

    /// "9.9 / 16 GB"
    private static func describe(_ memory: SystemReadings.Memory) -> String {
        let gigabyte = 1_073_741_824.0
        let used = (Double(memory.used) / gigabyte).formatted(.number.precision(.fractionLength(1)))
        return "\(used) / \(Int((Double(memory.total) / gigabyte).rounded())) GB"
    }
}
