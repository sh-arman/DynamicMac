import Darwin
import DesignSystem
import DropletKit
import Foundation
import Observation
import SwiftUI

/// Processor and memory use, from the public Mach calls that also work in the sandbox. There is no public call for
/// the graphics processor or for temperatures, so they are left out.
@Observable
public final class SystemDroplet: Droplet {
    public let info = DropletInfo(
        id: "system", name: "System", symbol: "gauge.with.dots.needle.33percent",
        summary: "How busy the processor and the memory are.", placement: .widget, units: 3)

    struct Memory: Equatable {
        var used: UInt64
        var total: UInt64

        var share: Double { total > 0 ? Double(used) / Double(total) : 0 }
    }

    /// Two minutes, with one value every three seconds.
    static let capacity = 40

    /// From 0 to 1, the newest last.
    private(set) var processor: [Double] = []
    private(set) var memory: Memory?
    @ObservationIgnored private var ticks: Ticks?
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Every call of `mach_host_self` takes another reference to the port, so there is only one.
    @ObservationIgnored private let host = mach_host_self()

    public init() {}

    public func start() {
        guard task == nil else { return }
        task = Task { [weak self] in
            while !Task.isCancelled {
                self?.sample()
                // The first look has nothing to compare with, so the second one comes sooner.
                let pause: Duration = self?.processor.isEmpty == true ? .milliseconds(500) : .seconds(3)
                try? await Task.sleep(for: pause, tolerance: .milliseconds(500))
            }
        }
    }

    public func stop() {
        task?.cancel()
        (task, ticks, memory, processor) = (nil, nil, nil, [])
    }

    public func setAwake(_ isAwake: Bool) { if isAwake { start() } else { stop() } }

    public func makeView() -> AnyView { AnyView(SystemWidget(info: info, droplet: self)) }

    func sample() {
        if let new = readTicks() {
            if let share = ticks.flatMap({ new.share(since: $0) }) {
                processor = Array((processor + [share]).suffix(Self.capacity))
            }
            ticks = new
        }
        let current = readMemory()
        if current != memory { memory = current }
    }

    /// Time the processor has spent since the Mac started. The counters start over when they are full.
    struct Ticks: Equatable {
        var busy: UInt32
        var idle: UInt32

        func share(since old: Ticks) -> Double? {
            let (busy, idle) = (Double(busy &- old.busy), Double(idle &- old.idle))
            return busy + idle > 0 ? busy / (busy + idle) : nil
        }
    }

    private func readTicks() -> Ticks? {
        var load = host_cpu_load_info()
        var count = mach_msg_type_number_t(
            MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &load) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        // User, system, idle and nice.
        let (user, system, idle, nice) = load.cpu_ticks
        return Ticks(busy: user &+ system &+ nice, idle: idle)
    }

    /// What apps use, what is wired and what is compressed, without files that macOS only keeps around.
    private func readMemory() -> Memory? {
        var statistics = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &statistics) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        var pageSize: vm_size_t = 0
        guard result == KERN_SUCCESS, host_page_size(host, &pageSize) == KERN_SUCCESS else { return nil }
        let apps =
            UInt64(statistics.internal_page_count)
            - min(
                UInt64(statistics.purgeable_count), UInt64(statistics.internal_page_count))
        let pages = apps + UInt64(statistics.wire_count) + UInt64(statistics.compressor_page_count)
        let total = ProcessInfo.processInfo.physicalMemory
        return Memory(used: min(pages * UInt64(pageSize), total), total: total)
    }
}

private struct SystemWidget: View {
    let info: DropletInfo
    let droplet: SystemDroplet

    var body: some View {
        let processor = droplet.processor.last
        let memory = droplet.memory
        VStack(alignment: .leading, spacing: Spacing.small) {
            WidgetHeader(info: info)
            HStack(spacing: Spacing.small) {
                gauge(processor, symbol: "cpu", name: "CPU", color: .orange)
                gauge(memory?.share, symbol: "memorychip", name: "Memory", color: .purple)
            }
            HStack(spacing: Spacing.small) {
                caption("\(ProcessInfo.processInfo.activeProcessorCount) cores")
                caption(memory.map(Self.describe) ?? "")
            }
            // Until it has two minutes of values, the line starts with what there is.
            Sparkline(droplet.processor, capacity: max(droplet.processor.count, 8), color: .orange)
                .frame(maxHeight: .infinity)
        }
    }

    private func gauge(_ value: Double?, symbol: String, name: String, color: Color) -> some View {
        HStack(spacing: Spacing.snug) {
            Ring(value ?? 0, symbol: symbol, color: color).frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: -2) {
                Share(value.map { Int(($0 * 100).rounded()) })
                Text(name).font(.detail).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.detail).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// "9.9 / 16 GB"
    private static func describe(_ memory: SystemDroplet.Memory) -> String {
        let gigabyte = 1_073_741_824.0
        let used = (Double(memory.used) / gigabyte).formatted(.number.precision(.fractionLength(1)))
        return "\(used) / \(Int((Double(memory.total) / gigabyte).rounded())) GB"
    }
}
