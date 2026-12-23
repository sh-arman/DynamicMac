import AppKit
import SwiftUI

/// The cover of what plays, and where the visible part of the island wants it. The island draws it once, so it
/// moves and grows instead of appearing twice.
public struct SharedArtwork {
    public let image: NSImage
    public let cornerRadius: CGFloat
    public let place: Anchor<CGRect>
    /// The list the cover is in, if there is one.
    public var list: Anchor<CGRect>?

    public struct Key: PreferenceKey {
        public static var defaultValue: SharedArtwork? { nil }

        public static func reduce(value: inout SharedArtwork?, nextValue: () -> SharedArtwork?) {
            value = nextValue() ?? value
        }
    }
}

extension EnvironmentValues {
    /// Only on inside the island.
    @Entry public var sharesArtwork = false
}

/// A cover that takes all the space it gets.
public struct Artwork: View {
    @Environment(\.sharesArtwork) private var isShared
    private let image: NSImage
    private let cornerRadius: CGFloat

    public init(_ image: NSImage, cornerRadius: CGFloat) {
        self.image = image
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        if isShared {
            Color.clear.anchorPreference(key: SharedArtwork.Key.self, value: .bounds) {
                SharedArtwork(image: image, cornerRadius: cornerRadius, place: $0)
            }
        } else {
            Color.clear
                .overlay { Image(nsImage: image).resizable().scaledToFill() }
                .clipShape(.rect(cornerRadius: cornerRadius, style: .continuous))
        }
    }
}
