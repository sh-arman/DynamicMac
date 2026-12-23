import AppKit
import DropletKit
import Observation
import SwiftUI

/// Shows one notice at a time, the way the user set its kind, and keeps the others until it is their turn.
@Observable
final class NoticeCenter {
    let settings: NoticeSettings
    private(set) var current: IslandNotice?
    /// Nobody sees a notice while the display sleeps.
    @ObservationIgnored var isAwake = true { didSet { advance() } }
    /// An open island has room for urgent notices only.
    @ObservationIgnored var showsOnlyUrgent: () -> Bool = { false }
    /// The pointer is on the notice, so it stays.
    @ObservationIgnored var isInUse: () -> Bool = { false }
    @ObservationIgnored private var waiting: [IslandNotice] = []
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let play: (String) -> Void
    private static let limit = 20

    init(settings: NoticeSettings, play: @escaping (String) -> Void = { NSSound(named: $0)?.play() }) {
        self.settings = settings
        self.play = play
    }

    func post(_ original: IslandNotice) {
        guard let notice = styled(original) else { return }
        wait(notice)
        if let current, notice.priority > current.priority || (notice.priority, current.priority) == (.low, .low) {
            // A more important one goes first. Of two confirmations, only the newer one matters.
            if current.priority > .low {
                waiting.insert(current, at: 0)
                waiting[0].isSilent = true
            }
            self.current = nil
        }
        if waiting.count > Self.limit, let least = waiting.map(\.priority).min(),
            let index = waiting.firstIndex(where: { $0.priority == least })
        {
            waiting.remove(at: index)
        }
        advance()
    }

    /// Returns `nil` for a notice that the user does not want, or not now.
    private func styled(_ notice: IslandNotice) -> IslandNotice? {
        guard let kind = notice.kind else { return notice }
        let style = settings.values[style: kind]
        guard style != .off, !settings.values.isQuiet(kind, at: .now) else { return nil }
        var result = notice
        result.duration = result.duration * settings.length.factor
        if style == .brief {
            result.isBrief = true
            // There is no place beside the notch while the island is open.
            result.priority = min(result.priority, .normal)
        }
        return result
    }

    /// Several of one kind that nobody has seen yet become one, so that ten messages at once are not ten notices.
    private func wait(_ notice: IslandNotice) {
        guard let kind = notice.kind, notice.priority > .low,
            let index = waiting.firstIndex(where: { $0.kind == kind })
        else { return waiting.append(notice) }
        let older = waiting.remove(at: index)
        // The charger or a timer has one state, and only the newest one is true.
        guard ![.battery, .timer].contains(kind) else { return waiting.append(notice) }
        let count = older.count + notice.count
        var group = IslandNotice(
            kind: kind, count: count, duration: max(older.duration, notice.duration), priority: notice.priority,
            expires: max(older.expires, notice.expires), open: notice.open
        ) {
            AnyView(NoticeLabel(kind.summary(count), symbol: kind.symbol, tint: kind.tint, open: notice.open))
        }
        group.isBrief = notice.isBrief
        waiting.append(group)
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
        if let kind = next.kind, !next.isSilent, settings.sounds.contains(kind) { play(settings.sound) }
        if let kind = next.kind, NSWorkspace.shared.isVoiceOverEnabled {
            AccessibilityNotification.Announcement(kind.summary(next.count)).post()
        }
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
