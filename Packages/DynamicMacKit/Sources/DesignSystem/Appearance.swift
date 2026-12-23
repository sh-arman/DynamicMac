import AppKit
import CoreKit
import SwiftUI

public nonisolated enum Theme: String, CaseIterable, Codable, Sendable {
    case system, light, dark
    /// The user's own values. The other modes ignore them, but do not forget them.
    case custom
}

public nonisolated enum Backdrop: String, CaseIterable, Codable, Sendable {
    case clear, frosted, aurora, solid

    public var title: String {
        switch self {
        case .clear: "Clear glass"
        case .frosted: "Frosted glass"
        case .aurora: "Aurora"
        case .solid: "Solid"
        }
    }
}

/// How every surface of the app is drawn.
public nonisolated struct Look: Equatable, Sendable {
    public struct Fill: Equatable, Sendable {
        public var backdrop: Backdrop
        /// 0 lets everything behind show through, 1 hides it.
        public var density: Double
        /// Colors the background. `nil` is neutral.
        public var tint: Color?

        public init(
            backdrop: Backdrop = .frosted, density: Double = AppearancePreferences.standardDensity, tint: Color? = nil
        ) {
            self.backdrop = backdrop
            self.density = density
            self.tint = tint
        }
    }

    public var window = Fill()
    public var island = Fill()
    /// How much neutral gray covers the background of the dark island.
    public var islandShade = 0.88
    public var accent = Color.accentColor
    // Multiples of the standard strength.
    public var surface = 1.0
    public var border = 1.0
    public var shadow = 1.0
    public var corners = 1.0
    public var motion = MotionLevel.full

    public init() {}

    public func radius(_ standard: CGFloat) -> CGFloat { standard * corners }
}

private nonisolated struct LookKey: EnvironmentKey {
    static let defaultValue = Look()
}

extension EnvironmentValues {
    public nonisolated var look: Look {
        get { self[LookKey.self] }
        set { self[LookKey.self] = newValue }
    }
}

/// The user's choices for every window of the app.
public typealias AppearanceSettings = PreferenceStore<AppearancePreferences>

public nonisolated struct AppearancePreferences: Preferences {
    public static let standardDensity = 0.72

    public var theme = Theme.system
    /// Whether Custom is light or dark. Never `custom` itself.
    public var customBase = Theme.system
    public var backdrop = Backdrop.frosted
    public var density = Self.standardDensity
    /// Hex colors. `nil` is the Mac's accent color, and neutral for the two backgrounds.
    public var accentHex: String?
    public var tintHex: String?
    public var islandTintHex: String?
    /// `nil` is the same as the windows.
    public var islandBackdrop: Backdrop?
    public var islandDensity = Self.standardDensity
    /// Whether the open island is dark even when the rest of the app is light.
    public var keepsIslandDark = true
    public var surface = 1.0
    public var border = 1.0
    public var shadow = 1.0
    public var corners = 1.0
    public var motion = MotionLevel.full
    /// Whether low-power mode is on now. Has no key, because it is saved elsewhere.
    public var savesPower = false

    public static let accents: [(name: String, hex: String)] = [
        ("Blue", "3B82F6"), ("Violet", "7C5CFF"), ("Pink", "F0529C"), ("Orange", "FF8A3D"), ("Green", "2FBF71"),
        ("Teal", "19B5C8"),
    ]

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case theme
        case customBase = "customThemeBase"
        case backdrop
        case density = "backdropDensity"
        case accentHex = "accentColor"
        case tintHex = "backdropColor"
        case islandTintHex = "islandBackdropColor"
        case islandBackdrop
        case islandDensity = "islandBackdropDensity"
        case keepsIslandDark = "islandStaysDark"
        case surface = "surfaceStrength"
        case border = "borderStrength"
        case shadow = "shadowStrength"
        case corners = "cornerRoundness"
        case motion = "motionLevel"
    }

    public var accent: Color { accentHex.flatMap(Color.init(hex:)) ?? .accentColor }

    /// Light, dark, or the same as the Mac.
    public var base: Theme { theme == .custom ? customBase : theme }

    public var look: Look {
        var look = chosenLook
        guard savesPower else { return look }
        // Glass is worked out again whenever something moves behind it.
        (look.window.backdrop, look.island.backdrop) = (.solid, .solid)
        look.motion = look.motion.reduced(true)
        return look
    }

    private var chosenLook: Look {
        var look = Look()
        look.accent = accent
        look.window = Look.Fill(backdrop: backdrop, density: density)
        look.island = look.window
        guard theme == .custom else { return look }
        look.window.tint = tintHex.flatMap(Color.init(hex:))
        look.island = Look.Fill(
            backdrop: islandBackdrop ?? backdrop, density: islandDensity,
            tint: islandTintHex.flatMap(Color.init(hex:)))
        // Enough for white text in front of a bright wallpaper. The rest is up to the user.
        look.islandShade = look.island.backdrop == .clear ? 0.3 : 0.08
        look.surface = surface
        look.border = border
        look.shadow = shadow
        look.corners = corners
        look.motion = motion
        return look
    }
}

extension PreferenceStore where Values == AppearancePreferences {
    public var look: Look { values.look }

    /// Changes every window at once, including the ones AppKit draws.
    public func apply() {
        NSApplication.shared.appearance =
            switch values.base {
            case .light: NSAppearance(named: .aqua)
            case .dark: NSAppearance(named: .darkAqua)
            case .system, .custom: nil
            }
    }
}

extension View {
    /// Gives a window's content the user's colors and background.
    public func styled(by settings: AppearanceSettings) -> some View {
        modifier(Styled(settings: settings))
    }
}

private struct Styled: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let settings: AppearanceSettings

    func body(content: Content) -> some View {
        var look = settings.look
        look.motion = look.motion.reduced(reduceMotion)
        return content.environment(\.look, look).tint(scheme == .dark ? look.accent.lightened : look.accent)
    }
}

extension Color {
    public nonisolated init?(hex: String) {
        guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return nil }
        self.init(
            .sRGB, red: Double(value >> 16 & 0xFF) / 255, green: Double(value >> 8 & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255)
    }

    /// Strong colors are hard to read as text on a dark background.
    var lightened: Color {
        Color(nsColor: NSColor(self).blended(withFraction: 0.35, of: .white) ?? NSColor(self))
    }

    public var hex: String? {
        guard let color = NSColor(self).usingColorSpace(.sRGB) else { return nil }
        let parts = [color.redComponent, color.greenComponent, color.blueComponent]
        return parts.map { String(format: "%02X", Int((min(max($0, 0), 1) * 255).rounded())) }.joined()
    }
}
