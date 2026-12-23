import AppKit
import Observation
import SwiftUI

public enum Theme: String, CaseIterable, Sendable {
    case system, light, dark

    var appearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

public nonisolated enum Backdrop: String, CaseIterable, Sendable {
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

/// How floating surfaces are drawn.
public nonisolated struct Look: Equatable, Sendable {
    public var backdrop = Backdrop.frosted
    public var accent = Color.accentColor
    /// 0 lets everything behind show through, 1 hides it.
    public var density = 0.35

    public init(backdrop: Backdrop = .frosted, accent: Color = .accentColor, density: Double = 0.35) {
        self.backdrop = backdrop
        self.accent = accent
        self.density = density
    }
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
@Observable
public final class AppearanceSettings {
    public var theme: Theme {
        didSet {
            defaults.set(theme.rawValue, forKey: "theme")
            apply()
        }
    }
    public var backdrop: Backdrop { didSet { defaults.set(backdrop.rawValue, forKey: "backdrop") } }
    public var density: Double { didSet { defaults.set(density, forKey: "backdropDensity") } }
    /// A hex color, or `nil` for the accent color of the Mac.
    public var accentHex: String? { didSet { defaults.set(accentHex, forKey: "accentColor") } }
    /// Whether the open island is dark even when the rest of the app is light.
    public var keepsIslandDark: Bool { didSet { defaults.set(keepsIslandDark, forKey: "islandStaysDark") } }

    public static let accents: [(name: String, hex: String)] = [
        ("Blue", "3B82F6"), ("Violet", "7C5CFF"), ("Pink", "F0529C"), ("Orange", "FF8A3D"), ("Green", "2FBF71"),
        ("Teal", "19B5C8"),
    ]

    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        theme = defaults.string(forKey: "theme").flatMap(Theme.init) ?? .system
        backdrop = defaults.string(forKey: "backdrop").flatMap(Backdrop.init) ?? .frosted
        density = defaults.object(forKey: "backdropDensity") as? Double ?? 0.35
        accentHex = defaults.string(forKey: "accentColor")
        keepsIslandDark = defaults.object(forKey: "islandStaysDark") as? Bool ?? true
    }

    public var accent: Color { accentHex.flatMap(Color.init(hex:)) ?? .accentColor }
    public var look: Look { Look(backdrop: backdrop, accent: accent, density: density) }

    /// Changes every window at once, including the ones AppKit draws.
    public func apply() {
        NSApplication.shared.appearance = theme.appearance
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
    let settings: AppearanceSettings

    func body(content: Content) -> some View {
        content.environment(\.look, settings.look).tint(scheme == .dark ? settings.accent.lightened : settings.accent)
    }
}

extension Color {
    public init?(hex: String) {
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
