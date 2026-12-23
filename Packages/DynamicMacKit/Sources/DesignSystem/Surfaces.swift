import SwiftUI

extension View {
    /// A quiet card for content. Content never gets glass: glass is for surfaces that float above it.
    public func cardSurface(isHighlighted: Bool = false) -> some View {
        background(
            isHighlighted ? AnyShapeStyle(.tint.opacity(0.22)) : AnyShapeStyle(.primary.opacity(0.07)),
            in: .rect(cornerRadius: Radius.card, style: .continuous))
    }

    /// The backing of a floating panel: Liquid Glass on macOS 26 and later, a system material before that,
    /// and an opaque fill when the user reduces transparency.
    public func floatingSurface<S: InsettableShape>(in shape: S) -> some View {
        modifier(FloatingSurface(shape: shape))
    }

    /// The main action of a window.
    @ViewBuilder public func prominentButton() -> some View {
        if #available(macOS 26, *) {
            buttonStyle(.glassProminent)
        } else {
            buttonStyle(.borderedProminent)
        }
    }
}

private struct FloatingSurface<S: InsettableShape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let shape: S

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background { shape.fill(Color(nsColor: .windowBackgroundColor)).shadow(radius: 20, y: 8) }
                .overlay { shape.strokeBorder(.separator) }
        } else if #available(macOS 26, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content
                .background(.regularMaterial, in: shape)
                .background { shape.fill(.black.opacity(0.1)).shadow(radius: 20, y: 8) }
                .overlay { shape.strokeBorder(.white.opacity(0.15)) }
        }
    }
}
