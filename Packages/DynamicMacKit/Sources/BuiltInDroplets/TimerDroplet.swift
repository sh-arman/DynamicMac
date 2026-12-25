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
    var focusMinutes = 25
    var breakMinutes = 5
    var longBreakMinutes = 15
    var rounds = 4
    var startsNext = true

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case minutes = "timerMinutes"
        case playsSound = "timerSound"
        case focusMinutes = "timerFocus"
        case breakMinutes = "timerBreak"
        case longBreakMinutes = "timerLongBreak"
        case rounds = "timerRounds"
        case startsNext = "timerStartsNext"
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

    /// Focus and breaks in turn, also known as Pomodoro.
    struct Session: Equatable {
        var isBreak = false
        var round = 1

        /// `nil` after the last break.
        func next(of rounds: Int) -> Session? {
            if !isBreak { return Session(isBreak: true, round: round) }
            return round < rounds ? Session(round: round + 1) : nil
        }
    }

    public let settings: TimerSettings
    private(set) var session: Session?
    private(set) var state = State.idle
    private(set) var remaining: TimeInterval = 0
    /// What it was started with.
    private(set) var total: TimeInterval = 0
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let onFinish: (String) -> Void
    @ObservationIgnored fileprivate let takeScreenshot: () -> Void

    public init(
        defaults: UserDefaults, takeScreenshot: @escaping () -> Void = {}, onFinish: @escaping (String) -> Void
    ) {
        settings = TimerSettings(defaults: defaults)
        self.takeScreenshot = takeScreenshot
        self.onFinish = onFinish
    }

    public var status: CompactStatus? {
        guard state != .idle else { return nil }
        return CompactStatus(
            symbol: !state.isRunning ? "pause.fill" : session?.isBreak == true ? "cup.and.saucer.fill" : "timer",
            text: Self.format(remaining), tint: tint,
            importance: 2)
    }

    var tint: Color { session?.isBreak == true ? .mint : .orange }

    public func start() {}
    public func stop() { cancel() }
    public func makeView() -> AnyView { AnyView(TimerWidget(timer: self)) }

    /// The lengths the user picked.
    public var minutes: [Int] { settings.values.choices }
    public var isActive: Bool { state != .idle }
    public var hasSound: Bool {
        get { settings.playsSound }
        set { settings.playsSound = newValue }
    }
    public func begin(minutes: Int) { begin(TimeInterval(minutes * 60)) }

    public func beginFocus() {
        let first = Session()
        begin(length(of: first))
        session = first
    }

    private func length(of session: Session) -> TimeInterval {
        let values = settings.values
        let minutes =
            !session.isBreak
            ? values.focusMinutes : session.round < values.rounds ? values.breakMinutes : values.longBreakMinutes
        return TimeInterval(minutes * 60)
    }

    func begin(_ seconds: TimeInterval) {
        session = nil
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
        session = nil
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
            finish()
        }
    }

    func finish() {
        let ended = session
        cancel()
        if settings.playsSound { NSSound(named: "Glass")?.play() }
        guard let ended else { return onFinish("Time is up") }
        guard let next = ended.next(of: settings.rounds) else { return onFinish("All \(ended.round) rounds are done") }
        total = length(of: next)
        if settings.startsNext {
            run(until: .now.addingTimeInterval(total))
        } else {
            (remaining, state) = (total, .paused(remaining: total))
        }
        session = next
        onFinish(next.isBreak ? "Time for a break" : "Time to focus")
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
            WidgetHeader(info: timer.info) {
                Button(action: timer.takeScreenshot) {
                    Image(systemName: "camera.viewfinder").font(.badge).foregroundStyle(.secondary)
                        .frame(width: 24, height: 18).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Take Screenshot")
                .accessibilityLabel("Take Screenshot")
                if let session = timer.session {
                    Text("\(session.isBreak ? "Break" : "Focus") \(session.round) of \(timer.settings.rounds)")
                        .font(.detail).foregroundStyle(timer.tint).lineLimit(1)
                } else if timer.state == .idle {
                    Button("Focus") { timer.beginFocus() }
                        .buttonStyle(.plain)
                        .font(.detail.weight(.semibold))
                        .foregroundStyle(.orange)
                        .help("\(timer.settings.focusMinutes) minutes of focus, then a break")
                }
            }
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
                Meter(timer.remaining / max(timer.total, 1), color: timer.tint)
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
