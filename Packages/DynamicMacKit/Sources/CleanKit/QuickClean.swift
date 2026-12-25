import DesignSystem
import SwiftUI

/// A round button as large as the rings beside it. One press cleans, and the button shows the work.
public struct QuickCleanButton: View {
    private let cleaner: Cleaner

    public init(cleaner: Cleaner) { self.cleaner = cleaner }

    public var body: some View {
        Button {
            cleaner.beginQuick()
        } label: {
            CleanSymbol(phase: cleaner.isQuick ? cleaner.phase : .start)
        }
        .buttonStyle(RoundAction(isWorking: cleaner.isQuick))
        // The page is at work on the same files.
        .disabled(cleaner.isBusy && !cleaner.isQuick)
        .allowsHitTesting(!cleaner.isQuick)
        .help("Clean: moves app caches and old logs to the Trash")
        .accessibilityLabel("Clean")
    }
}

/// Lighter under the pointer, smaller while pressed, pale when it cannot be used.
private struct RoundAction: ButtonStyle {
    let isWorking: Bool

    func makeBody(configuration: Configuration) -> some View {
        Surface(configuration: configuration, isWorking: isWorking)
    }

    private struct Surface: View {
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.look) private var look
        @State private var isHovered = false
        let configuration: Configuration
        let isWorking: Bool

        var body: some View {
            let strength = isWorking ? 0 : configuration.isPressed ? 0.42 : isHovered && isEnabled ? 0.3 : 0.18
            configuration.label
                .background(.teal.opacity(strength), in: .circle)
                .overlay {
                    Circle().strokeBorder(.teal.opacity(isWorking ? 0 : isHovered && isEnabled ? 0.7 : 0.35))
                }
                .scaleEffect(configuration.isPressed ? 0.93 : 1)
                .opacity(isEnabled ? 1 : 0.4)
                .contentShape(.circle)
                .onHover { isHovered = $0 }
                .animation(look.motion == .off ? nil : .easeOut(duration: 0.15), value: isHovered)
                .animation(look.motion == .off ? nil : .easeOut(duration: 0.1), value: configuration.isPressed)
        }
    }
}

/// Stops the clean, or puts its result away.
public struct QuickCleanClose: View {
    private let cleaner: Cleaner

    public init(cleaner: Cleaner) { self.cleaner = cleaner }

    public var body: some View {
        if cleaner.isQuick {
            Button {
                cleaner.endQuick()
            } label: {
                Image(systemName: "xmark").font(.badge).foregroundStyle(.secondary)
                    .frame(width: 24, height: 18).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .help(cleaner.isBusy ? "Stop" : "Done")
            .accessibilityLabel(cleaner.isBusy ? "Stop Cleaning" : "Done Cleaning")
        }
    }
}

/// How much there is and how much was cleaned, in the place of the graph.
public struct QuickCleanPanel: View {
    @Environment(\.look) private var look
    private let cleaner: Cleaner
    private let allow: () -> Void
    private let showFiles: () -> Void

    public init(cleaner: Cleaner, allow: @escaping () -> Void, showFiles: @escaping () -> Void) {
        self.cleaner = cleaner
        self.allow = allow
        self.showFiles = showFiles
    }

    public var body: some View {
        HStack(spacing: Spacing.small) {
            if cleaner.needsQuickFolder {
                Text(cleaner.quickProblem ?? "Allow the caches folder once. Files go to the Trash.")
                    .font(Self.note).foregroundStyle(.secondary).lineLimit(3).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Button("Allow…", action: allow).buttonStyle(TintedCapsule()).fixedSize()
                    .accessibilityLabel("Allow App Caches…")
            } else {
                let (title, detail) = texts
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.cardTitle).monospacedDigit().contentTransition(.numericText()).lineLimit(1)
                    Text(detail).font(Self.note).foregroundStyle(.secondary).lineLimit(1)
                }
                .minimumScaleFactor(0.7)
                .layoutPriority(1)
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                if cleaner.phase == .finished {
                    Button(action: showFiles) { Image(systemName: "list.bullet") }
                        .buttonStyle(TintedCapsule(color: .primary)).fixedSize()
                        .help("Show Details")
                        .accessibilityLabel("Show Details")
                }
            }
        }
        .frame(maxHeight: .infinity)
        .animation(look.motion == .off ? nil : .snappy(duration: 0.3), value: cleaner.phase)
        .onAppear { cleaner.isQuickVisible = true }
        .onDisappear { cleaner.isQuickVisible = false }
        .task(id: cleaner.phase) {
            // The result leaves by itself, once someone could read it.
            guard cleaner.phase == .finished, (try? await Task.sleep(for: .seconds(8))) != nil else { return }
            cleaner.endQuick()
        }
    }

    private static let note = Font.system(size: 10.5, weight: .medium)

    private var texts: (title: String, detail: String) {
        let size = { (bytes: Int64) in bytes.formatted(.byteCount(style: .file)) }
        switch cleaner.phase {
        case .start: return ("Stopped", "Nothing was moved.")
        case .scanning:
            let found = cleaner.items.reduce(0) { $0 + $1.size }
            return (found > 0 ? "\(size(found)) found" : "Looking…", "In \(cleaner.quickNames)")
        case .review: return ("Nothing to clean", "Caches of open apps stay.")
        case .cleaning(let done, let total): return ("Cleaning…", "\(done) of \(total)")
        case .finished where cleaner.removed.count == 0:
            return ("Nothing was moved", "\(cleaner.failures.count) in use or changed")
        case .finished:
            return ("\(size(cleaner.removed.size)) cleaned", "Empty the Trash to free it.")
        }
    }
}

/// Turns while it looks, fills while it cleans, and ends as a green check mark.
private struct CleanSymbol: View {
    @Environment(\.look) private var look
    let phase: Cleaner.Phase

    var body: some View {
        let isDone = phase == .finished
        let color = isDone ? Color.green : .teal
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let circle = Circle().inset(by: side * Ring.line / 2)
            let line = StrokeStyle(lineWidth: side * Ring.line, lineCap: .round)
            ZStack {
                if phase != .start { circle.stroke(color.opacity(0.2), style: line) }
                if phase == .scanning {
                    Turning { circle.trim(from: 0, to: 0.28).stroke(color, style: line) }
                } else {
                    circle.trim(from: 0, to: share).stroke(color, style: line).rotationEffect(.degrees(-90))
                        // The round end of an empty line would leave a dot.
                        .opacity(share > 0 ? 1 : 0)
                        .animation(look.motion == .off ? nil : .easeInOut(duration: 0.6), value: share)
                }
                Image(systemName: isDone ? "checkmark" : "sparkles")
                    .font(.system(size: side * Ring.symbolSize, weight: isDone ? .bold : .medium))
                    .foregroundStyle(color)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: isDone)
            }
            .frame(width: side, height: side)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private var share: Double {
        switch phase {
        case .cleaning(let done, let total): Double(done) / Double(max(total, 1))
        case .finished: 1
        case .start, .scanning, .review: 0
        }
    }
}

private struct Turning<Content: View>: View {
    @Environment(\.look) private var look
    @State private var isTurned = false
    @ViewBuilder let content: Content

    var body: some View {
        content
            .rotationEffect(.degrees(isTurned ? 270 : -90))
            .animation(
                look.motion == .full ? .linear(duration: 1).repeatForever(autoreverses: false) : nil, value: isTurned
            )
            .onAppear { isTurned = true }
    }
}

/// Like the buttons of the timer card.
private struct TintedCapsule: ButtonStyle {
    var color = Color.teal

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .frame(height: 22)
            .background(color.opacity(configuration.isPressed ? 0.36 : 0.18), in: .capsule)
            .contentShape(.capsule)
    }
}
