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
    /// What it was started with.
    private(set) var total: TimeInterval = 0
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

    /// The lengths the user picked.
    public var minutes: [Int] { settings.values.choices }
    public var isActive: Bool { state != .idle }
    public func begin(minutes: Int) { begin(TimeInterval(minutes * 60)) }

    func begin(_ seconds: TimeInterval) {
        total = seconds
        run(until: .now.addingTimeInterval(seconds))
    }

    func toggle() {
        switch state {
        case .running(let end):
            task?.cancel()
            remaining = max(end.timeIntervalSinceNow, 0)
            state = .paused(remaining: remaining)
        case .paused(let remaining): run(until: .now.addingTimeInterval(remaining))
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
        VStack(alignment: .leading, spacing: 0) {
            WidgetHeader(info: timer.info)
            Spacer(minLength: 0)
            if timer.state == .idle {
                Text("--:--").font(.display).foregroundStyle(.tertiary).accessibilityHidden(true)
                Spacer(minLength: 0)
                HStack(spacing: Spacing.tiny) {
                    ForEach(timer.settings.values.choices, id: \.self) { StartButton(minutes: $0, timer: timer) }
                }
            } else {
                HStack(spacing: Spacing.snug) {
                    Text(TimerDroplet.format(timer.remaining))
                        .font(.display)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                    Spacer(minLength: 0)
                    RoundButton(
                        timer.state.isRunning ? "Pause" : "Resume",
                        symbol: timer.state.isRunning ? "pause.fill" : "play.fill"
                    ) { timer.toggle() }
                    RoundButton("Cancel", symbol: "xmark") { timer.cancel() }
                }
                Spacer(minLength: 0)
                Meter(timer.remaining / max(timer.total, 1), color: .orange)
            }
        }
    }
}

private struct StartButton: View {
    let minutes: Int
    let timer: TimerDroplet
    @State private var isHovered = false

    var body: some View {
        Button {
            timer.begin(Double(minutes) * 60)
        } label: {
            Text("\(minutes)m")
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(.orange)
                .frame(maxWidth: 64, minHeight: 26)
                .background(.orange.opacity(isHovered ? 0.32 : 0.18), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel("Start a \(minutes) minute timer")
    }
}
