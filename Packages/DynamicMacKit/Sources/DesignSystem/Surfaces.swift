import AppKit
import SwiftUI

extension View {
    /// A quiet card for content. Content never gets glass: glass is for surfaces that float above it.
    public func cardSurface(isHighlighted: Bool = false, radius: CGFloat = Radius.card) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return
            background(
                isHighlighted ? AnyShapeStyle(.tint.opacity(0.24)) : AnyShapeStyle(.primary.opacity(0.07)), in: shape
            )
            .overlay {
                // A lit upper edge, as on a pane of glass.
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.22), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.75)
            }
    }

    /// The backing of a floating panel, in the style the user picked.
    public func floatingSurface<S: InsettableShape>(in shape: S) -> some View {
        clipShape(shape).background { Pane(shape: shape) }
    }

    /// The main action of a window.
    @ViewBuilder public func prominentButton() -> some View {
        if #available(macOS 26, *) {
            buttonStyle(.glassProminent)
        } else {
            buttonStyle(.borderedProminent)
        }
    }

    /// A secondary action in the island. The system styles look disabled there, because the island is never
    /// the active window.
    public func quietButton() -> some View {
        buttonStyle(QuietButtonStyle())
    }
}

/// Liquid Glass on macOS 26 and later, a system material before that, and an opaque fill when the user
/// reduces transparency.
public struct Pane<S: InsettableShape>: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.look) private var look
    private let shape: S

    public init(shape: S) {
        self.shape = shape
    }

    public var body: some View {
        ZStack {
            if reduceTransparency || look.backdrop == .solid {
                shape.fill(base).shadow(color: .black.opacity(0.25), radius: 20, y: 8)
                if !reduceTransparency { shape.fill(look.accent.opacity(0.05)) }
            } else {
                glass
                if look.backdrop == .aurora { Aurora(accent: look.accent).clipShape(shape).opacity(0.55) }
                shape.fill(base.opacity(look.density * (look.backdrop == .clear ? 0.7 : 1)))
            }
            shape.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(0.45), .white.opacity(0.08), .white.opacity(0.2)],
                    startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        }
        .accessibilityHidden(true)
    }

    private var base: Color { Color(nsColor: .windowBackgroundColor) }

    @ViewBuilder private var glass: some View {
        if #available(macOS 26, *) {
            Color.clear.glassEffect(look.backdrop == .clear ? .clear : .regular, in: shape)
        } else {
            shape.fill(look.backdrop == .clear ? .ultraThinMaterial : .regularMaterial)
                .shadow(color: .black.opacity(0.2), radius: 20, y: 8)
        }
    }
}

/// Soft color fields in the accent color and its neighbors.
public struct Aurora: View {
    private let accent: Color

    public init(accent: Color) {
        self.accent = accent
    }

    public var body: some View {
        GeometryReader { proxy in
            let reach = max(proxy.size.width, proxy.size.height)
            ZStack {
                field(accent, at: .topLeading, reach: reach * 0.8)
                field(accent, hue: 45, at: .bottomTrailing, reach: reach * 0.85)
                field(accent, hue: -50, at: UnitPoint(x: 0.9, y: 0), reach: reach * 0.6)
            }
        }
    }

    private func field(_ color: Color, hue: Double = 0, at center: UnitPoint, reach: CGFloat) -> some View {
        RadialGradient(
            colors: [color.opacity(0.75), color.opacity(0)], center: center, startRadius: 0, endRadius: reach
        )
        .hueRotation(.degrees(hue))
    }
}

private struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(.primary.opacity(configuration.isPressed ? 0.28 : 0.16), in: .capsule)
            .contentShape(.capsule)
    }
}
