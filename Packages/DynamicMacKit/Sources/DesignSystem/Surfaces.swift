import AppKit
import SwiftUI

extension View {
    /// A quiet card for content. Content never gets glass: glass is for surfaces that float above it.
    public func cardSurface(isHighlighted: Bool = false, radius: CGFloat = Radius.card) -> some View {
        modifier(CardSurface(isHighlighted: isHighlighted, radius: radius))
    }

    /// The backing of a floating panel, in the style the user picked.
    public func floatingSurface(radius: CGFloat = Radius.panel) -> some View {
        modifier(FloatingSurface(radius: radius))
    }

    /// Clips to corners that follow the user's roundness.
    public func rounded(_ radius: CGFloat) -> some View {
        modifier(Rounded(radius: radius))
    }

    /// The background of a row that can be pointed at and selected.
    public func rowSurface(isSelected: Bool, isHovered: Bool) -> some View {
        modifier(RowSurface(isSelected: isSelected, isHovered: isHovered))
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

/// An edge that catches light from above, as on a pane of glass. Increase Contrast draws it plainly.
private struct LitEdge<S: InsettableShape>: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.look) private var look
    let shape: S
    let top: Double
    let bottom: Double

    var body: some View {
        if contrast == .increased {
            shape.strokeBorder(.primary.opacity(0.6))
        } else {
            shape.strokeBorder(
                LinearGradient(
                    colors: [.white.opacity(min(top * look.border, 1)), .white.opacity(min(bottom * look.border, 1))],
                    startPoint: .top, endPoint: .bottom))
        }
    }
}

private struct CardSurface: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.look) private var look
    let isHighlighted: Bool
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: look.radius(radius), style: .continuous)
        content
            .background {
                // White lifts a card off the glass in both modes. The trace of black is for white backgrounds.
                let white: (top: Double, bottom: Double) = scheme == .dark ? (0.08, 0.14) : (0.42, 0.42)
                shape.fill(
                    LinearGradient(
                        colors: [white.top, white.bottom].map { .white.opacity(min($0 * look.surface, 1)) },
                        startPoint: .top, endPoint: .bottom))
                if scheme == .light { shape.fill(.black.opacity(0.035 * look.surface)) }
                if isHighlighted { shape.fill(.tint.opacity(0.24)) }
            }
            .overlay { LitEdge(shape: shape, top: scheme == .dark ? 0.12 : 0.7, bottom: scheme == .dark ? 0.12 : 0.2) }
    }
}

private struct FloatingSurface: ViewModifier {
    @Environment(\.look) private var look
    let radius: CGFloat

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: look.radius(radius), style: .continuous)
        content.clipShape(shape).background { Pane(shape: shape) }
    }
}

private struct Rounded: ViewModifier {
    @Environment(\.look) private var look
    let radius: CGFloat

    func body(content: Content) -> some View {
        content.clipShape(.rect(cornerRadius: look.radius(radius), style: .continuous))
    }
}

private struct RowSurface: ViewModifier {
    @Environment(\.look) private var look
    let isSelected: Bool
    let isHovered: Bool

    func body(content: Content) -> some View {
        content.background(
            isSelected ? AnyShapeStyle(.tint.opacity(0.28)) : AnyShapeStyle(.primary.opacity(isHovered ? 0.07 : 0)),
            in: .rect(cornerRadius: look.radius(Radius.control), style: .continuous)
        )
        .contentShape(.rect)
    }
}

/// Liquid Glass on macOS 26 and later, a system material before that, and an opaque fill when the user
/// reduces transparency.
public struct Pane<S: InsettableShape>: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.look) private var look
    private let shape: S
    private let fill: Look.Fill?
    private let isInMotion: Bool
    private let hasEdge: Bool

    /// Without a fill, the pane looks like the app's windows.
    /// - Parameter isInMotion: Whether the shape changes while it is on the screen. A gradient along a changing edge is
    ///   painted by the processor for each picture, so the edge is plain then, and the shadow is left to the owner.
    /// - Parameter hasEdge: Off for a pane that fills a window, whose own edge is enough.
    public init(shape: S, fill: Look.Fill? = nil, isInMotion: Bool = false, hasEdge: Bool = true) {
        self.shape = shape
        self.fill = fill
        self.isInMotion = isInMotion
        self.hasEdge = hasEdge
    }

    public var body: some View {
        let current = fill ?? look.window
        ZStack {
            if reduceTransparency || current.backdrop == .solid {
                shape.fill(base).shadow(color: .black.opacity(shadow(0.25)), radius: isInMotion ? 0 : 20, y: 8)
                if !reduceTransparency, let tint = current.tint { shape.fill(tint.opacity(0.3)) }
            } else {
                glass(current.backdrop)
                if current.backdrop == .aurora { Aurora(accent: look.accent).clipShape(shape).opacity(0.55) }
                shape.fill(base.opacity(current.density * (current.backdrop == .clear ? 0.6 : 1)))
                if let tint = current.tint { shape.fill(tint.opacity(0.1 + 0.25 * current.density)) }
            }
            if isInMotion {
                shape.strokeBorder(
                    contrast == .increased ? AnyShapeStyle(.primary.opacity(0.6)) : AnyShapeStyle(.white.opacity(edge)))
            } else if hasEdge {
                LitEdge(shape: shape, top: 0.45, bottom: 0.12)
            }
        }
        .accessibilityHidden(true)
    }

    private var base: Color { Color(nsColor: .windowBackgroundColor) }
    private var edge: Double { min(0.18 * look.border, 1) }
    private func shadow(_ strength: Double) -> Double { isInMotion ? 0 : min(strength * look.shadow, 1) }

    @ViewBuilder private func glass(_ backdrop: Backdrop) -> some View {
        if #available(macOS 26, *) {
            Color.clear.glassEffect(backdrop == .clear ? .clear : .regular, in: shape)
        } else {
            shape.fill(backdrop == .clear ? .ultraThinMaterial : .regularMaterial)
                .shadow(color: .black.opacity(shadow(0.2)), radius: isInMotion ? 0 : 20, y: 8)
        }
    }
}

/// The background of the island: the user's glass under a neutral gray, so that no wallpaper colors its cards.
public struct IslandPane<S: InsettableShape>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.look) private var look
    private let shape: S

    public init(shape: S) {
        self.shape = shape
    }

    public var body: some View {
        Pane(shape: shape, fill: look.island, isInMotion: true)
        if scheme == .dark { shape.fill(Color(white: 0.11).opacity(look.islandShade)) }
    }
}

/// The background of a page: solid, with a trace of the colors the user picked for the glass beside it. Glass behind a
/// whole page would make macOS mix all of it again for each blink of a cursor.
public struct PageBackground: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.look) private var look

    public init() {}

    public var body: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor)
            if !reduceTransparency {
                if look.window.backdrop == .aurora { Aurora(accent: look.accent).opacity(0.14) }
                if let tint = look.window.tint { tint.opacity(0.03 + 0.06 * look.window.density) }
            }
        }
        .accessibilityHidden(true)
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
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, Spacing.medium)
            .padding(.vertical, 5)
            .background(.primary.opacity(configuration.isPressed ? 0.28 : 0.16), in: .capsule)
            .contentShape(.capsule)
    }
}
