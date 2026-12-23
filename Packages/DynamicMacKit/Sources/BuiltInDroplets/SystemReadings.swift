import AppKit
import Darwin
import Foundation
import IOKit

/// One look at the Mac, from public calls that also work in the sandbox. There is no public call for the graphics
/// processor or for temperatures in degrees, and the sandbox hides every process that is not an app.
nonisolated enum SystemReadings {
    /// Every call of `mach_host_self` takes another reference to the port, so there is only one.
    private static let host = mach_host_self()

    // MARK: Processor

    /// Time the processor has spent since the Mac started. The counters start over when they are full.
    struct Ticks: Equatable {
        var busy: UInt32
        var idle: UInt32

        func share(since old: Ticks) -> Double? {
            let (busy, idle) = (Double(busy &- old.busy), Double(idle &- old.idle))
            return busy + idle > 0 ? busy / (busy + idle) : nil
        }
    }

    static func ticks() -> Ticks? {
        var load = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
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

    // MARK: Memory

    struct Memory: Equatable {
        var used: UInt64
        var total: UInt64

        var share: Double { total > 0 ? Double(used) / Double(total) : 0 }
        var available: UInt64 { total - min(used, total) }
    }

    /// What apps use, what is wired and what is compressed, without files that macOS only keeps around.
    static func memory() -> Memory? {
        var statistics = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &statistics) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        var pageSize: vm_size_t = 0
        guard result == KERN_SUCCESS, host_page_size(host, &pageSize) == KERN_SUCCESS else { return nil }
        let apps =
            UInt64(statistics.internal_page_count)
            - min(UInt64(statistics.purgeable_count), UInt64(statistics.internal_page_count))
        let pages = apps + UInt64(statistics.wire_count) + UInt64(statistics.compressor_page_count)
        let total = ProcessInfo.processInfo.physicalMemory
        return Memory(used: min(pages * UInt64(pageSize), total), total: total)
    }

    // MARK: Traffic

    /// Bytes since the Mac started, in both directions.
    struct Traffic: Equatable {
        var incoming: UInt64 = 0
        var outgoing: UInt64 = 0

        /// Bytes per second. A disk or network that went away makes the total smaller, and then there is no answer.
        func rate(since old: Traffic, seconds: Double) -> Rate? {
            guard seconds > 0, incoming >= old.incoming, outgoing >= old.outgoing else { return nil }
            return Rate(
                incoming: Double(incoming - old.incoming) / seconds,
                outgoing: Double(outgoing - old.outgoing) / seconds)
        }
    }

    struct Rate: Equatable {
        var incoming: Double
        var outgoing: Double
    }

    /// Bytes through each network interface. The fields have 64 bits, but macOS fills only 32 of them and then starts
    /// over, every 4 GB.
    struct Interfaces: Equatable {
        struct Counter: Equatable {
            var incoming: UInt32
            var outgoing: UInt32
        }

        var counters: [UInt16: Counter] = [:]

        /// Bytes per second. After a long pause a counter may have started over more than once.
        func rate(since old: Interfaces, seconds: Double) -> Rate? {
            guard seconds > 0, seconds < 60 else { return nil }
            var (incoming, outgoing) = (0.0, 0.0)
            for (id, counter) in counters {
                guard let before = old.counters[id] else { continue }
                incoming += Double(counter.incoming &- before.incoming)
                outgoing += Double(counter.outgoing &- before.outgoing)
            }
            return Rate(incoming: incoming / seconds, outgoing: outgoing / seconds)
        }
    }

    /// Wi-Fi and Ethernet. A VPN sends its data through one of them, so counting it too would count it twice.
    static func network() -> Interfaces? {
        var query: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var size = 0
        guard sysctl(&query, 6, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        // The list can grow between the two calls.
        size += 4096
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&query, 6, &bytes, &size, nil, 0) == 0 else { return nil }
        var result = Interfaces()
        bytes.withUnsafeBytes { buffer in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= size {
                let header = buffer.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                guard header.ifm_msglen > 0 else { break }
                if Int32(header.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= size {
                    let message = buffer.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                    if name(of: UInt32(message.ifm_index)).hasPrefix("en") {
                        result.counters[message.ifm_index] = Interfaces.Counter(
                            incoming: UInt32(truncatingIfNeeded: message.ifm_data.ifi_ibytes),
                            outgoing: UInt32(truncatingIfNeeded: message.ifm_data.ifi_obytes))
                    }
                }
                offset += Int(header.ifm_msglen)
            }
        }
        return result
    }

    private static func name(of interface: UInt32) -> String {
        var name = [CChar](repeating: 0, count: Int(IF_NAMESIZE))
        guard if_indextoname(interface, &name) != nil else { return "" }
        return String(decoding: name.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
    }

    /// Read and written on all disks.
    static func disk() -> Traffic? {
        var iterator: io_iterator_t = 0
        guard
            IOServiceGetMatchingServices(
                kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator) == KERN_SUCCESS
        else { return nil }
        defer { IOObjectRelease(iterator) }
        var total: Traffic?
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            guard
                let values = IORegistryEntryCreateCFProperty(
                    service, "Statistics" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
                    as? [String: Any],
                let read = values["Bytes (Read)"] as? UInt64, let written = values["Bytes (Write)"] as? UInt64
            else { continue }
            total = Traffic(incoming: (total?.incoming ?? 0) + read, outgoing: (total?.outgoing ?? 0) + written)
        }
        return total
    }

    // MARK: Apps

    struct AppUse: Equatable, Identifiable {
        let id: pid_t
        let name: String
        let bundleID: String?
        /// 1 is one whole core, as in Activity Monitor.
        var processor: Double
        var memory: UInt64
    }

    /// The processor time each open app has used so far, in seconds, and its memory.
    @MainActor static func apps() -> [pid_t: (app: NSRunningApplication, seconds: Double, memory: UInt64)] {
        var base = mach_timebase_info_data_t()
        guard mach_timebase_info(&base) == KERN_SUCCESS, base.denom > 0 else { return [:] }
        let tick = Double(base.numer) / Double(base.denom) / 1_000_000_000
        var result: [pid_t: (app: NSRunningApplication, seconds: Double, memory: UInt64)] = [:]
        for app in NSWorkspace.shared.runningApplications {
            var task = proc_taskinfo()
            let size = Int32(MemoryLayout<proc_taskinfo>.size)
            guard proc_pidinfo(app.processIdentifier, PROC_PIDTASKINFO, 0, &task, size) == size else { continue }
            result[app.processIdentifier] = (
                app, Double(task.pti_total_user &+ task.pti_total_system) * tick, task.pti_resident_size
            )
        }
        return result
    }

    // MARK: Space

    struct Space: Equatable, Sendable {
        /// Including what macOS can clear when it is needed, as Finder shows it.
        var available: Int64
        var total: Int64

        var share: Double { total > 0 ? 1 - Double(available) / Double(total) : 0 }
    }

    /// Off the main thread, because macOS first works out what it could clear.
    @concurrent static func space() async -> Space? {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard let values = try? URL(filePath: "/").resourceValues(forKeys: keys),
            let total = values.volumeTotalCapacity, let available = values.volumeAvailableCapacityForImportantUsage,
            total > 0
        else { return nil }
        return Space(available: min(max(available, 0), Int64(total)), total: Int64(total))
    }
}
