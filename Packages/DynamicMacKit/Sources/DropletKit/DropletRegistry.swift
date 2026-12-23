import Foundation
import Observation

/// Owns the Droplets, and starts and stops them as the user turns them on and off.
@Observable
public final class DropletRegistry {
    public let droplets: [any Droplet]
    public private(set) var enabledIDs: Set<String>

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var isRunning = false
    private static let disabledKey = "disabledDroplets"

    /// Droplets in `offByDefault` need a permission or are not for everyone.
    public init(_ droplets: [any Droplet], offByDefault: Set<String> = [], defaults: UserDefaults) {
        self.droplets = droplets
        self.defaults = defaults
        let disabled = (defaults.array(forKey: Self.disabledKey) as? [String]).map(Set.init) ?? offByDefault
        enabledIDs = Set(droplets.map(\.info.id)).subtracting(disabled)
    }

    public var pages: [any Droplet] { enabled(.page) }
    public var widgets: [any Droplet] { enabled(.widget) }

    /// The first Droplet with something to say wins, in registration order.
    public var status: CompactStatus? { active.lazy.compactMap(\.status).first }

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

    public func setEnabled(_ isEnabled: Bool, _ id: String) {
        guard isEnabled != enabledIDs.contains(id), let droplet = droplets.first(where: { $0.info.id == id }) else {
            return
        }
        if isEnabled { enabledIDs.insert(id) } else { enabledIDs.remove(id) }
        defaults.set(droplets.map(\.info.id).filter { !enabledIDs.contains($0) }, forKey: Self.disabledKey)
        guard isRunning else { return }
        if isEnabled { droplet.start() } else { droplet.stop() }
    }

    private var active: [any Droplet] { droplets.filter { enabledIDs.contains($0.info.id) } }

    private func enabled(_ placement: DropletInfo.Placement) -> [any Droplet] {
        active.filter { $0.info.placement == placement }
    }
}
