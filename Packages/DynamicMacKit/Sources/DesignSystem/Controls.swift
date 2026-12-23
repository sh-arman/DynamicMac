import SwiftUI

/// A borderless symbol button with a hover state, a tooltip and a spoken name.
public struct IconButton: View {
    private let title: String
    private let symbol: String
    private let isSelected: Bool
    private let action: () -> Void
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
                .font(.system(size: 13, weight: .medium))
                .frame(width: 28, height: 24)
                .background(.primary.opacity(isSelected ? 0.18 : isHovered ? 0.1 : 0), in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .foregroundStyle(isSelected || isHovered ? .primary : .secondary)
        .onHover { isHovered = $0 }
        .animation(Motion.quick, value: isHovered)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A filter that can be switched on.
public struct Chip: View {
    private let title: String
    private let symbol: String
    private let isSelected: Bool
    private let action: () -> Void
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
                    isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary.opacity(isHovered ? 0.12 : 0.06)),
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
                .background(.primary.opacity(0.1), in: .rect(cornerRadius: 4))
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
