import DropletKit
import Foundation
import Observation

/// Shows one notice at a time and keeps the others until it is their turn, so none is lost.
@Observable
final class NoticeCenter {
    private(set) var current: IslandNotice?
    /// Nobody sees a notice while the display sleeps.
    @ObservationIgnored var isAwake = true { didSet { advance() } }
    /// An open island has room for urgent notices only.
    @ObservationIgnored var showsOnlyUrgent: () -> Bool = { false }
    /// The pointer is on the notice, so it stays.
    @ObservationIgnored var isInUse: () -> Bool = { false }
    @ObservationIgnored private var waiting: [IslandNotice] = []
    @ObservationIgnored private var task: Task<Void, Never>?
    private static let limit = 20

    func post(_ notice: IslandNotice) {
        waiting.append(notice)
        if let current, notice.priority > current.priority || (notice.priority, current.priority) == (.low, .low) {
            // A more important one goes first. Of two confirmations, only the newer one matters.
            if current.priority > .low { waiting.insert(current, at: 0) }
            self.current = nil
        }
        if waiting.count > Self.limit, let least = waiting.map(\.priority).min(),
            let index = waiting.firstIndex(where: { $0.priority == least })
        {
            waiting.remove(at: index)
        }
        advance()
    }

    func dismiss() {
        current = nil
        advance()
    }

    /// Call when an island has opened or closed.
    func advance() {
        waiting.removeAll { $0.expires < .now }
        guard isAwake, current == nil else { return }
        let candidates = showsOnlyUrgent() ? waiting.filter { $0.priority == .urgent } : waiting
        guard let highest = candidates.map(\.priority).max(),
            let next = candidates.first(where: { $0.priority == highest })
        else { return }
        waiting.removeAll { $0 == next }
        current = next
        task?.cancel()
        task = Task { [weak self] in
            if let isDone = next.isDone {
                let end = ContinuousClock.now + next.duration
                while !Task.isCancelled, !isDone(), .now < end { try? await Task.sleep(for: .milliseconds(300)) }
            } else {
                try? await Task.sleep(for: next.duration)
            }
            while !Task.isCancelled, next.isDone?() != true, self?.isInUse() == true {
                try? await Task.sleep(for: .milliseconds(300))
            }
            if !Task.isCancelled { self?.dismiss() }
        }
    }

    func stop() {
        task?.cancel()
        waiting = []
        current = nil
    }
}
