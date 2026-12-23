import AppKit
import CoreKit
import DesignSystem
import DropletKit
import Observation
import SwiftUI

public typealias TimerSettings = PreferenceStore<TimerPreferences>

public nonisolated struct TimerPreferences: Preferences {
    static let range = 1...600

    var minutes = [5, 15, 25, 60]
    var playsSound = true

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case minutes = "timerMinutes"
        case playsSound = "timerSound"
    }

    /// Each length once, the shortest first.
    var choices: [Int] { Set(minutes.filter(Self.range.contains)).sorted() }
}

@Observable
public final class TimerDroplet: Droplet {
    public let info = DropletInfo(
        id: "timer", name: "Timer", symbol: "timer", summary: "A countdown beside the notch.", placement: .widget)

    enum State: Equatable {
        case idle
        case running(end: Date)
        case paused(remaining: TimeInterval)
    }

    public let settings: TimerSettings
    private(set) var state = State.idle
    private(set) var remaining: TimeInterval = 0
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let onFinish: () -> Void

    public init(defaults: UserDefaults, onFinish: @escaping () -> Void) {
        settings = TimerSettings(defaults: defaults)
        self.onFinish = onFinish
    }

    public var status: CompactStatus? {
        guard state != .idle else { return nil }
        return CompactStatus(
            symbol: state.isRunning ? "timer" : "pause.fill", text: Self.format(remaining), tint: .orange,
            importance: 2)
    }

    public func start() {}
    public func stop() { cancel() }
    public func makeView() -> AnyView { AnyView(TimerWidget(timer: self)) }

    func begin(_ seconds: TimeInterval) {
        run(until: .now.addingTimeInterval(seconds))
    }

    func toggle() {
        switch state {
        case .running(let end):
            task?.cancel()
            remaining = max(end.timeIntervalSinceNow, 0)
            state = .paused(remaining: remaining)
        case .paused(let remaining): begin(remaining)
        case .idle: break
        }
    }

    func cancel() {
        task?.cancel()
        state = .idle
        remaining = 0
    }

    private func run(until end: Date) {
        task?.cancel()
        state = .running(end: end)
        remaining = end.timeIntervalSinceNow
        // Counts against the clock, so sleep or a busy Mac cannot make it drift.
        task = Task { [weak self] in
            while !Task.isCancelled {
                let left = end.timeIntervalSinceNow
                guard left > 0 else { break }
                self?.remaining = left
                try? await Task.sleep(for: .seconds(min(left, left.truncatingRemainder(dividingBy: 1) + 0.01)))
            }
            guard !Task.isCancelled, let self else { return }
            cancel()
            if settings.playsSound { NSSound(named: "Glass")?.play() }
            onFinish()
        }
    }

    static func format(_ interval: TimeInterval) -> String {
        let duration = Duration.seconds(interval.rounded(.up))
        return duration.formatted(
            .time(pattern: interval >= 3600 ? .hourMinuteSecond : .minuteSecond(padMinuteToLength: 1)))
    }
}

extension TimerDroplet.State {
    var isRunning: Bool { if case .running = self { true } else { false } }
}

private struct TimerWidget: View {
    let timer: TimerDroplet

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            WidgetHeader(info: timer.info)
            if timer.state == .idle {
                Spacer(minLength: 0)
                HStack(spacing: Spacing.snug) {
                    ForEach(timer.settings.values.choices, id: \.self) { minutes in
                        Button("\(minutes)") { timer.begin(Double(minutes) * 60) }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                            .controlSize(.small)
                            .accessibilityLabel("Start a \(minutes) minute timer")
                    }
                }
                Text("Minutes").font(.caption2).foregroundStyle(.secondary)
                Spacer(minLength: 0)
            } else {
                HStack {
                    Text(TimerDroplet.format(timer.remaining))
                        .font(.number)
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Spacer(minLength: 0)
                    IconButton(
                        timer.state.isRunning ? "Pause" : "Resume",
                        symbol: timer.state.isRunning ? "pause.fill" : "play.fill"
                    ) { timer.toggle() }
                    IconButton("Cancel", symbol: "xmark") { timer.cancel() }
                }
            }
        }
    }
}
