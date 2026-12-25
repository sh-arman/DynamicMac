import SwiftUI

/// A borderless symbol button with a hover state, a tooltip and a spoken name.
public struct IconButton: View {
    private let title: String
    private let symbol: String
    private let isSelected: Bool
    private let action: () -> Void
    @Environment(\.look) private var look
    @State private var isHovered = false

    public init(_ title: String, symbol: String, isSelected: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.control)
                .frame(width: 28, height: 24)
                .background(.primary.opacity(isSelected ? 0.18 : isHovered ? 0.1 : 0), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .foregroundStyle(isSelected || isHovered ? .primary : .secondary)
        .onHover { isHovered = $0 }
        .animation(look.motion.quick, value: isHovered)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A round button with a visible body, for the few actions that belong to a whole panel or card.
public struct RoundButton: View {
    private let title: String
    private let symbol: String
    private let isSelected: Bool
    private let size: CGFloat
    private let action: () -> Void
    @Environment(\.look) private var look
    @Environment(\.isInBar) private var isInBar
    @State private var isHovered = false

    public init(
        _ title: String, symbol: String, isSelected: Bool = false, size: CGFloat = 30, action: @escaping () -> Void
    ) {
        self.title = title
        self.symbol = symbol
        self.isSelected = isSelected
        self.size = size
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size * 0.43, weight: .medium))
                .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size, height: size)
                .background(background, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(look.motion.quick, value: isHovered)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var background: AnyShapeStyle {
        if isInBar, isSelected { return AnyShapeStyle(.tint.opacity(0.28)) }
        return AnyShapeStyle(.primary.opacity(isHovered ? 0.22 : isInBar ? 0 : 0.12))
    }
}

/// A row of tabs or round buttons with one background.
public struct Bar<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) { self.content = content() }

    public var body: some View {
        HStack(spacing: Spacing.hair) { content }
            .padding(Spacing.hair)
            .background(.primary.opacity(0.07), in: .capsule)
            // The continuous style draws short lines beside its round ends.
            .overlay { Capsule(style: .circular).strokeBorder(.primary.opacity(0.14)) }
            .environment(\.isInBar, true)
    }
}

extension EnvironmentValues {
    /// The bar around a button has the background already.
    @Entry var isInBar = false
}

/// A filter that can be switched on.
public struct Chip: View {
    private let title: String
    private let symbol: String
    private let isSelected: Bool
    private let action: () -> Void
    @Environment(\.look) private var look
    @State private var isHovered = false

    public init(_ title: String, symbol: String, isSelected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.callout)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    // The tint is lighter in the dark, too light for white text.
                    isSelected ? AnyShapeStyle(look.accent) : AnyShapeStyle(.primary.opacity(isHovered ? 0.12 : 0.06)),
                    in: .capsule
                )
                .foregroundStyle(isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

public struct KeyHint: View {
    private let keys: String
    private let title: String

    public init(_ keys: String, _ title: String) {
        self.keys = keys
        self.title = title
    }

    public var body: some View {
        HStack(spacing: Spacing.tiny) {
            Text(keys)
                .font(.caption.monospaced())
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(.primary.opacity(0.1), in: .rect(cornerRadius: Radius.badge))
            Text(title).font(.caption)
        }
        .foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
    }
}

public struct EmptyMessage: View {
    private let title: String
    private let detail: String
    private let symbol: String

    public init(_ title: String, detail: String, symbol: String) {
        self.title = title
        self.detail = detail
        self.symbol = symbol
    }

    public var body: some View {
        VStack(spacing: Spacing.small) {
            Image(systemName: symbol)
                .font(.title)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(title).font(.headline)
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Says what a widget needs, with one action.
public struct Prompt<Action: View>: View {
    private let text: String
    private let symbol: String
    private let action: Action

    public init(_ text: String, symbol: String, @ViewBuilder action: () -> Action = { EmptyView() }) {
        self.text = text
        self.symbol = symbol
        self.action = action()
    }

    public var body: some View {
        HStack(spacing: Spacing.medium) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Spacing.snug) {
                Text(text)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Spacing.snug) { action }.quietButton()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// A white symbol on a color, as in System Settings.
public struct SymbolTile: View {
    private let symbol: String
    private let color: Color

    public init(_ symbol: String, color: Color) {
        self.symbol = symbol
        self.color = color
    }

    public var body: some View {
        Image(systemName: symbol)
            .font(.badge)
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(color.gradient, in: .rect(cornerRadius: Radius.badge, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A slider with a name and words for its two ends.
public struct LevelSlider: View {
    private let title: String
    private let ends: (low: String, high: String)
    private let range: ClosedRange<Double>
    @Binding private var value: Double

    public init(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>, low: String, high: String) {
        self.title = title
        self.range = range
        ends = (low, high)
        _value = value
    }

    public var body: some View {
        Slider(value: $value, in: range) {
            Text(title)
        } minimumValueLabel: {
            end(ends.low)
        } maximumValueLabel: {
            end(ends.high)
        }
        .accessibilityLabel(title)
    }

    private func end(_ text: String) -> some View {
        Text(text).font(.caption).foregroundStyle(Color.secondary).frame(width: 44)
    }
}

/// A search field that stays one line high.
public struct SearchField: View {
    private let title: String
    @Binding private var text: String

    public init(_ title: String, text: Binding<String>) {
        self.title = title
        _text = text
    }

    public var body: some View {
        TextField(title, text: $text)
            .textFieldStyle(.roundedBorder)
            .lineLimit(1)
            .frame(minWidth: 90, maxWidth: 220)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Puts its views side by side and starts a new line when one is full, so none is cut off.
public nonisolated struct FlowRow: Layout {
    public init() {}

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(proposal.width ?? .infinity, subviews)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (view, frame) in zip(subviews, frames(bounds.width, subviews)) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: .unspecified)
        }
    }

    private func frames(_ width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        var (x, y, line) = (CGFloat.zero, CGFloat.zero, CGFloat.zero)
        return subviews.map { view in
            let size = view.sizeThatFits(.unspecified)
            if x > 0, x + size.width > width + 0.5 { (x, y, line) = (0, y + line + Spacing.snug, 0) }
            defer { (x, line) = (x + size.width + Spacing.snug, max(line, size.height)) }
            return CGRect(origin: CGPoint(x: x, y: y), size: size)
        }
    }
}
