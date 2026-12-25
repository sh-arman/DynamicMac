import DesignSystem
import SwiftUI

/// Starts a clean inside the card, and ends it there.
public struct QuickCleanButton: View {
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
        } else {
            Button {
                cleaner.beginQuick()
            } label: {
                // The narrowest island has room for the symbol only.
                ViewThatFits(in: .horizontal) {
                    Label("Clean", systemImage: "sparkles")
                    Image(systemName: "sparkles")
                }
            }
            .buttonStyle(TintedCapsule())
            .disabled(cleaner.isBusy)
            .help("Move app caches and old logs to the Trash")
            .accessibilityLabel("Clean")
        }
    }
}

/// Look, confirm, result, in the space of a card.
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
        let (title, detail) = texts
        VStack(alignment: .leading, spacing: Spacing.small) {
            HStack(spacing: Spacing.medium) {
                CleanRing(phase: cleaner.phase).frame(width: 40, height: 40)
                VStack(alignment: .leading, spacing: Spacing.hair) {
                    Text(title).font(.cardTitle).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                        .contentTransition(.numericText())
                    Text(detail).font(.detail).foregroundStyle(.secondary).lineLimit(2).minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity)
            .accessibilityElement(children: .combine)
            HStack(spacing: Spacing.small) {
                if cleaner.needsQuickFolder {
                    Button("Allow App Caches…", action: allow).buttonStyle(TintedCapsule())
                } else if cleaner.phase == .review, !cleaner.selected.isEmpty {
                    Button("Clean Now") { cleaner.clean() }.buttonStyle(TintedCapsule()).layoutPriority(1)
                    Button(action: showFiles) {
                        ViewThatFits(in: .horizontal) {
                            Text("Show Files")
                            Image(systemName: "list.bullet")
                        }
                    }
                    .buttonStyle(TintedCapsule(color: .primary))
                    .help("Show Files")
                    .accessibilityLabel("Show Files")
                }
            }
        }
        .animation(look.motion == .off ? nil : .snappy(duration: 0.3), value: cleaner.phase)
        .onAppear { cleaner.isQuickVisible = true }
        .onDisappear { cleaner.isQuickVisible = false }
        .task(id: cleaner.phase) {
            // The result leaves by itself, once someone could read it.
            guard cleaner.phase == .finished, (try? await Task.sleep(for: .seconds(8))) != nil else { return }
            cleaner.endQuick()
        }
    }

    private var texts: (title: String, detail: String) {
        let size = { (bytes: Int64) in bytes.formatted(.byteCount(style: .file)) }
        if cleaner.needsQuickFolder {
            return ("Allow it once", cleaner.quickProblem ?? "macOS asks you to confirm the folder with app caches.")
        }
        let selected = cleaner.selected
        switch cleaner.phase {
        case .start: return ("Stopped", "Nothing was moved.")
        case .scanning:
            let found = cleaner.items.reduce(0) { $0 + $1.size }
            return (found > 0 ? "\(size(found)) found" : "Looking…", "In \(cleaner.quickNames)")
        case .review where selected.isEmpty:
            return ("Nothing to clean", "Caches of open apps and of macOS stay.")
        case .review:
            return (
                "\(size(selected.reduce(0) { $0 + $1.size })) to clean",
                "\(selected.count) \(selected.count == 1 ? "item" : "items") from \(cleaner.quickNames)"
            )
        case .cleaning(let done, let total): return ("Cleaning…", "\(done) of \(total)")
        case .finished where cleaner.removed.count == 0:
            return ("Nothing was moved", "\(cleaner.failures.count) in use or changed")
        case .finished:
            let left = cleaner.failures.isEmpty ? "" : " \(cleaner.failures.count) left in place."
            return ("\(size(cleaner.removed.size)) cleaned", "Empty the Trash to free the space.\(left)")
        }
    }
}

/// Turns while it looks, fills while it cleans, and ends as a green check mark.
private struct CleanRing: View {
    let phase: Cleaner.Phase

    var body: some View {
        let isDone = phase == .finished
        let color = isDone ? Color.green : .teal
        let line = StrokeStyle(lineWidth: 5, lineCap: .round)
        ZStack {
            Circle().inset(by: 2.5).stroke(color.opacity(0.25), style: line)
            if phase == .scanning {
                Turning { Circle().inset(by: 2.5).trim(from: 0, to: 0.28).stroke(color, style: line) }
            } else {
                Circle().inset(by: 2.5).trim(from: 0, to: share).stroke(color, style: line)
                    .rotationEffect(.degrees(-90))
            }
            Image(systemName: isDone ? "checkmark" : "sparkles")
                .font(.system(size: 14, weight: .bold)).foregroundStyle(color)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: isDone)
        }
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
            .labelStyle(Tight())
            .lineLimit(1)
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .frame(height: 22)
            .background(color.opacity(configuration.isPressed ? 0.36 : 0.18), in: .capsule)
            .contentShape(.capsule)
    }

    private struct Tight: LabelStyle {
        func makeBody(configuration: Configuration) -> some View {
            HStack(spacing: Spacing.tiny) {
                configuration.icon.font(.system(size: 10, weight: .bold))
                configuration.title
            }
        }
    }
}
