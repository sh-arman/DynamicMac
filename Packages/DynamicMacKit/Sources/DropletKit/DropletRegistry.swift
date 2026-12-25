import CoreKit
import Foundation
import Observation

/// Owns the Droplets, starts and stops them, and remembers where the user put them.
@Observable
public final class DropletRegistry {
    public let droplets: [any Droplet]
    public private(set) var enabledIDs: Set<String>
    public private(set) var order: [String]
    /// How many of the three columns each widget takes.
    public private(set) var columns: [String: Int]

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var isRunning = false
    private static let disabledKey = "disabledDroplets"
    private static let orderKey = "dropletOrder"
    private static let columnsKey = "dropletColumns"
    /// Until version 0.3 a widget was only narrow or wide.
    private static let wideKey = "wideDroplets"

    public init(_ droplets: [any Droplet], defaults: UserDefaults) {
        self.droplets = droplets
        self.defaults = defaults
        let ids = droplets.map(\.info.id)
        enabledIDs = Set(ids).subtracting(defaults.stringArray(forKey: Self.disabledKey) ?? [])
        // Droplets that are new in this version go to the end.
        let saved = defaults.stringArray(forKey: Self.orderKey)?.filter(ids.contains) ?? []
        order = saved + ids.filter { !saved.contains($0) }
        columns = Self.originalColumns(droplets)
        if let saved = defaults.dictionary(forKey: Self.columnsKey) as? [String: Int] {
            columns.merge(saved.mapValues(Self.allowed)) { $1 }
        } else if let wide = defaults.stringArray(forKey: Self.wideKey) {
            for id in ids { columns[id] = wide.contains(id) ? 2 : 1 }
        }
    }

    private static func originalColumns(_ droplets: [any Droplet]) -> [String: Int] {
        Dictionary(uniqueKeysWithValues: droplets.map { ($0.info.id, $0.info.startsWide ? 2 : 1) })
    }

    private static func allowed(_ columns: Int) -> Int { min(max(columns, 1), 3) }

    /// Whether the user, or a preset, has arranged the Droplets before.
    public var isArranged: Bool {
        [Self.disabledKey, Self.orderKey, Self.columnsKey, Self.wideKey].contains { defaults.object(forKey: $0) != nil }
    }

    public var pages: [any Droplet] { enabled(.page) }
    public var widgets: [any Droplet] { enabled(.widget) }
    /// The widgets that have something to show now.
    public var cards: [any Droplet] { widgets.filter(\.hasContent) }
    public var buttons: [any Droplet] { enabled(.button) }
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

    /// Also reaches the ones that are off, so that they know when they start.
    public func setPace(_ pace: Pace) { for droplet in droplets { droplet.setPace(pace) } }

    public func setEnabled(_ isEnabled: Bool, _ id: String) {
        guard isEnabled != enabledIDs.contains(id), let droplet = droplets.first(where: { $0.info.id == id }) else {
            return
        }
        if isEnabled { enabledIDs.insert(id) } else { enabledIDs.remove(id) }
        defaults.set(droplets.map(\.info.id).filter { !enabledIDs.contains($0) }, forKey: Self.disabledKey)
        guard isRunning else { return }
        if isEnabled { droplet.start() } else { droplet.stop() }
    }

    /// Puts a Droplet before or after another one, and turns it on if it was off.
    public func move(_ id: String, beside target: String, after: Bool) {
        guard id != target, order.contains(id), order.contains(target) else { return }
        var new = order.filter { $0 != id }
        guard let index = new.firstIndex(of: target) else { return }
        new.insert(id, at: after ? index + 1 : index)
        order = new
        defaults.set(order, forKey: Self.orderKey)
        setEnabled(true, id)
    }

    /// Puts a Droplet where another one is, in the same size. One that is in the island already trades places with it.
    /// Otherwise the other one leaves.
    public func put(_ id: String, inPlaceOf target: String) {
        guard id != target, let from = order.firstIndex(of: id), let to = order.firstIndex(of: target) else { return }
        order.swapAt(from, to)
        (columns[id], columns[target]) = (columns[target], columns[id])
        defaults.set(order, forKey: Self.orderKey)
        defaults.set(columns, forKey: Self.columnsKey)
        guard !enabledIDs.contains(id) else { return }
        setEnabled(true, id)
        setEnabled(false, target)
    }

    /// Moves a Droplet past its neighbor in the island.
    public func step(_ id: String, forward: Bool) {
        guard let droplet = droplets.first(where: { $0.info.id == id }) else { return }
        let ids = enabled(droplet.info.placement).map(\.info.id)
        guard let index = ids.firstIndex(of: id), ids.indices.contains(index + (forward ? 1 : -1)) else { return }
        move(id, beside: ids[index + (forward ? 1 : -1)], after: forward)
    }

    public func setColumns(_ count: Int, _ id: String) {
        columns[id] = Self.allowed(count)
        defaults.set(columns, forKey: Self.columnsKey)
    }

    /// Turns on exactly these Droplets, in this order. Widths that are not given go back to the original.
    public func arrange(_ ids: [String], columns widths: [String: Int]) {
        let known = droplets.map(\.info.id)
        let wanted = ids.filter(known.contains)
        order = wanted + known.filter { !wanted.contains($0) }
        defaults.set(order, forKey: Self.orderKey)
        columns = Self.originalColumns(droplets).merging(widths.mapValues(Self.allowed)) { $1 }
        defaults.set(columns, forKey: Self.columnsKey)
        for id in known { setEnabled(wanted.contains(id), id) }
    }

    /// Every Droplet in its original place and size.
    public func reset() {
        for droplet in droplets { setEnabled(true, droplet.info.id) }
        for key in [Self.disabledKey, Self.orderKey, Self.columnsKey, Self.wideKey] {
            defaults.removeObject(forKey: key)
        }
        order = droplets.map(\.info.id)
        columns = Self.originalColumns(droplets)
    }

    private var active: [any Droplet] { droplets.filter { enabledIDs.contains($0.info.id) } }

    private var ordered: [any Droplet] { order.compactMap { id in droplets.first { $0.info.id == id } } }

    private func enabled(_ placement: DropletInfo.Placement) -> [any Droplet] {
        ordered.filter { enabledIDs.contains($0.info.id) && $0.info.placement == placement }
    }
}
