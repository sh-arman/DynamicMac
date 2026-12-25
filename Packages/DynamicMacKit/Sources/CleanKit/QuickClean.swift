import DesignSystem
import SwiftUI

/// A ring like those of the processor and the memory. A click looks for what can go, and the ring shows the work.
public struct QuickCleanRing: View {
    @State private var isHovered = false
    private let cleaner: Cleaner

    public init(cleaner: Cleaner) { self.cleaner = cleaner }

    public var body: some View {
        Button {
            cleaner.beginQuick()
        } label: {
            VStack(spacing: Spacing.tiny) {
                CleanRing(phase: cleaner.isQuick ? cleaner.phase : .start, isHovered: isHovered)
                    .frame(width: 34, height: 34)
                Text("Clean").font(.detail).foregroundStyle(.secondary).fixedSize()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        // What it found is confirmed below, so a double click cannot do it.
        .allowsHitTesting(!cleaner.isQuick)
        .help("Move app caches and old logs to the Trash")
        .accessibilityLabel("Clean")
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

/// How much there is, the question, and how much was cleaned, in the place of the graph.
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
                Text(cleaner.quickProblem ?? "macOS asks once for the folder with app caches.")
                    .font(.detail).foregroundStyle(.secondary).lineLimit(4).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                Button("Allow…", action: allow).buttonStyle(TintedCapsule()).fixedSize()
                    .accessibilityLabel("Allow App Caches…")
            } else {
                let (title, detail) = texts
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.cardTitle).monospacedDigit().contentTransition(.numericText()).lineLimit(1)
                    Text(detail).font(.detail).foregroundStyle(.secondary).lineLimit(2)
                }
                .minimumScaleFactor(0.7)
                .layoutPriority(1)
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                if cleaner.phase == .review, !cleaner.selected.isEmpty {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Spacing.snug) {
                            files
                            confirm
                        }
                        confirm
                    }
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

    private var confirm: some View {
        Button("Clean Now") { cleaner.clean() }.buttonStyle(TintedCapsule()).fixedSize()
    }

    private var files: some View {
        Button(action: showFiles) { Image(systemName: "list.bullet") }
            .buttonStyle(TintedCapsule(color: .primary))
            .help("Show Files")
            .accessibilityLabel("Show Files")
    }

    private var texts: (title: String, detail: String) {
        let size = { (bytes: Int64) in bytes.formatted(.byteCount(style: .file)) }
        let selected = cleaner.selected
        switch cleaner.phase {
        case .start: return ("Stopped", "Nothing was moved.")
        case .scanning:
            let found = cleaner.items.reduce(0) { $0 + $1.size }
            return (found > 0 ? "\(size(found)) found" : "Looking…", "In \(cleaner.quickNames)")
        case .review where selected.isEmpty:
            return ("Nothing to clean", "Caches of open apps stay.")
        case .review:
            return (size(selected.reduce(0) { $0 + $1.size }), "to clean")
        case .cleaning(let done, let total): return ("Cleaning…", "\(done) of \(total)")
        case .finished where cleaner.removed.count == 0:
            return ("Nothing was moved", "\(cleaner.failures.count) in use or changed")
        case .finished:
            return ("\(size(cleaner.removed.size)) cleaned", "Empty the Trash to free the space.")
        }
    }
}

/// Turns while it looks, fills while it cleans, and ends as a green check mark. Under the pointer it closes once.
private struct CleanRing: View {
    @Environment(\.look) private var look
    let phase: Cleaner.Phase
    let isHovered: Bool

    var body: some View {
        let isDone = phase == .finished
        let color = isDone ? Color.green : .teal
        let circle = Circle().inset(by: 2.2)
        let line = StrokeStyle(lineWidth: 4.4, lineCap: .round)
        ZStack {
            circle.stroke(color.opacity(0.25), style: line)
            if phase == .scanning {
                Turning { circle.trim(from: 0, to: 0.28).stroke(color, style: line) }
            } else {
                circle.trim(from: 0, to: share).stroke(color, style: line).rotationEffect(.degrees(-90))
                    // Without a share, the round end of the line would leave a dot.
                    .opacity(share > 0 ? 1 : 0)
                    .animation(look.motion == .off ? nil : .easeInOut(duration: 0.6), value: share)
            }
            Image(systemName: isDone ? "checkmark" : "sparkles")
                .font(.system(size: 11.5, weight: isDone ? .bold : .medium)).foregroundStyle(color)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: isDone)
        }
        .accessibilityHidden(true)
    }

    private var share: Double {
        switch phase {
        case .start: isHovered ? 1 : 0
        case .cleaning(let done, let total): Double(done) / Double(max(total, 1))
        case .finished: 1
        case .scanning, .review: 0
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
