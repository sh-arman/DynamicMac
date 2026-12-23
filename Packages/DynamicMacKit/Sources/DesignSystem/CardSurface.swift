import SwiftUI

extension View {
    /// Liquid Glass on macOS 26 and later, a system material before that,
    /// and an opaque fill when the user reduces transparency.
    public func cardSurface() -> some View {
        modifier(CardSurface())
    }
}

private struct CardSurface: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private let shape = RoundedRectangle(cornerRadius: Radius.card, style: .continuous)

    func body(content: Content) -> some View {
        let padded = content.padding(Spacing.medium)
        if reduceTransparency {
            padded.background(Color(nsColor: .controlBackgroundColor), in: shape)
        } else if #available(macOS 26, *) {
            padded.glassEffect(.regular, in: shape)
        } else {
            padded.background(.regularMaterial, in: shape)
        }
    }
}
