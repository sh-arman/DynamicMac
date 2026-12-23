import Foundation
import Observation

/// Owns the Droplets, starts and stops them, and remembers where the user put them.
@Observable
public final class DropletRegistry {
    public let droplets: [any Droplet]
    public private(set) var enabledIDs: Set<String>
    public private(set) var order: [String]
    public private(set) var wideIDs: Set<String>

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var isRunning = false
    private static let disabledKey = "disabledDroplets"
    private static let orderKey = "dropletOrder"
    private static let wideKey = "wideDroplets"

    public init(_ droplets: [any Droplet], defaults: UserDefaults) {
        self.droplets = droplets
        self.defaults = defaults
        let ids = droplets.map(\.info.id)
        enabledIDs = Set(ids).subtracting(defaults.stringArray(forKey: Self.disabledKey) ?? [])
        // Droplets that are new in this version go to the end.
        let saved = defaults.stringArray(forKey: Self.orderKey)?.filter(ids.contains) ?? []
        order = saved + ids.filter { !saved.contains($0) }
        wideIDs = Set(
            defaults.stringArray(forKey: Self.wideKey) ?? droplets.filter(\.info.startsWide).map(\.info.id))
    }

    public var pages: [any Droplet] { enabled(.page) }
    public var widgets: [any Droplet] { enabled(.widget) }
    public var unused: [any Droplet] { ordered.filter { !enabledIDs.contains($0.info.id) } }

    /// The Droplets with something to say, the most important one first.
    public var activities: [IslandActivity] {
        active.compactMap { droplet in droplet.status.map { IslandActivity(id: droplet.info.id, status: $0) } }
            .enumerated()
            .sorted { ($1.element.status.importance, $0.offset) < ($0.element.status.importance, $1.offset) }
            .map(\.element)
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        for droplet in active { droplet.start() }
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        for droplet in active { droplet.stop() }
    }

    public func setAwake(_ isAwake: Bool) {
        guard isRunning else { return }
        for droplet in active { droplet.setAwake(isAwake) }
    }

    public func setEnabled(_ isEnabled: Bool, _ id: String) {
        guard isEnabled != enabledIDs.contains(id), let droplet = droplets.first(where: { $0.info.id == id }) else {
            return
        }
        if isEnabled { enabledIDs.insert(id) } else { enabledIDs.remove(id) }
        defaults.set(droplets.map(\.info.id).filter { !enabledIDs.contains($0) }, forKey: Self.disabledKey)
        guard isRunning else { return }
        if isEnabled { droplet.start() } else { droplet.stop() }
    }

    /// Puts a Droplet where another one is, and turns it on if it was off.
    public func move(_ id: String, to target: String) {
        guard id != target, let from = order.firstIndex(of: id), let to = order.firstIndex(of: target) else { return }
        order.remove(at: from)
        order.insert(id, at: to)
        defaults.set(order, forKey: Self.orderKey)
        setEnabled(true, id)
    }

    public func setWide(_ isWide: Bool, _ id: String) {
        if isWide { wideIDs.insert(id) } else { wideIDs.remove(id) }
        defaults.set(wideIDs.sorted(), forKey: Self.wideKey)
    }

    /// Every Droplet in its original place and size.
    public func reset() {
        for droplet in droplets { setEnabled(true, droplet.info.id) }
        for key in [Self.disabledKey, Self.orderKey, Self.wideKey] { defaults.removeObject(forKey: key) }
        order = droplets.map(\.info.id)
        wideIDs = Set(droplets.filter(\.info.startsWide).map(\.info.id))
    }

    private var active: [any Droplet] { droplets.filter { enabledIDs.contains($0.info.id) } }

    private var ordered: [any Droplet] { order.compactMap { id in droplets.first { $0.info.id == id } } }

    private func enabled(_ placement: DropletInfo.Placement) -> [any Droplet] {
        ordered.filter { enabledIDs.contains($0.info.id) && $0.info.placement == placement }
    }
}
