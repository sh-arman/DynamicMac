import AppKit
import DesignSystem
import IslandKit
import SwiftUI

struct AppearancePage: View {
    @Bindable var appearance: AppearanceSettings
    let island: IslandManager
    @State private var isConfirming = false

    private var isCustom: Bool { appearance.theme == .custom }

    var body: some View {
        Section {
            AppearancePreview(appearance: appearance)
                .listRowInsets(EdgeInsets())
        }
        Section {
            Picker("Mode", selection: $appearance.theme) {
                Text("Match Mac").tag(Theme.system)
                Text("Light").tag(Theme.light)
                Text("Dark").tag(Theme.dark)
                Text("Custom").tag(Theme.custom)
            }
            .pickerStyle(.segmented)
            if isCustom {
                Picker("Light or dark", selection: $appearance.customBase) {
                    Text("Match Mac").tag(Theme.system)
                    Text("Light").tag(Theme.light)
                    Text("Dark").tag(Theme.dark)
                }
            }
            Toggle("Keep the island dark", isOn: $appearance.keepsIslandDark)
        } footer: {
            if !isCustom { Text("Choose Custom to set the island, cards, edges, shadows, corners and motion.") }
        }
        .onChange(of: appearance.values.base) { appearance.apply() }
        .onChange(of: appearance.keepsIslandDark) { island.settingsChanged() }
        background
        if isCustom { islandBackground }
        color
        if isCustom { details }
        Section {
            Button("Restore Defaults…") { isConfirming = true }
                .confirmationDialog("Restore the original appearance?", isPresented: $isConfirming) {
                    Button("Restore Defaults", role: .destructive) { appearance.reset() }
                } message: {
                    Text("This resets everything on this page, including your Custom values.")
                }
        } footer: {
            Text("macOS makes the backgrounds opaque when Reduce Transparency is on in Accessibility.")
        }
    }

    private var background: some View {
        Section {
            HStack(spacing: Spacing.medium) {
                ForEach(Backdrop.allCases, id: \.self) { backdrop in
                    BackdropTile(backdrop: backdrop, isSelected: appearance.backdrop == backdrop) {
                        appearance.backdrop = backdrop
                    }
                }
            }
            .padding(.vertical, Spacing.tiny)
            .environment(\.look, appearance.look)
            if appearance.backdrop != .solid {
                LevelSlider("Opacity", value: $appearance.density, in: 0...0.95, low: "Clear", high: "Dense")
            }
            if isCustom { TintPicker(title: "Window color", hex: $appearance.tintHex) }
        } header: {
            Text(isCustom ? "Window background" : "Background")
        } footer: {
            if appearance.backdrop != .solid, appearance.density < 0.3 {
                Text("Text can be hard to read over a busy wallpaper. Raise the opacity if that happens.")
            }
        }
    }

    private var islandBackground: some View {
        Section("Island background") {
            Picker("Style", selection: $appearance.islandBackdrop) {
                Text("Same as windows").tag(Backdrop?.none)
                ForEach(Backdrop.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
            }
            if appearance.look.island.backdrop != .solid {
                LevelSlider("Opacity", value: $appearance.islandDensity, in: 0...0.95, low: "Clear", high: "Dense")
            }
            TintPicker(title: "Island color", hex: $appearance.islandTintHex)
        }
    }

    private var color: some View {
        Section("Accent color") {
            HStack(spacing: Spacing.medium) {
                swatch("Mac accent color", color: .accentColor, hex: nil)
                ForEach(AppearancePreferences.accents, id: \.hex) { accent in
                    swatch(accent.name, color: Color(hex: accent.hex) ?? .accentColor, hex: accent.hex)
                }
                Spacer()
                ColorPicker(
                    "Other color",
                    selection: Binding {
                        appearance.values.accent
                    } set: {
                        appearance.accentHex = $0.hex
                    }, supportsOpacity: false
                )
                .labelsHidden()
            }
        }
    }

    private var details: some View {
        Section("Details") {
            LevelSlider("Cards", value: $appearance.surface, in: 0...2, low: "Faint", high: "Strong")
            LevelSlider("Edges", value: $appearance.border, in: 0...2, low: "None", high: "Bright")
            LevelSlider("Shadows", value: $appearance.shadow, in: 0...2, low: "None", high: "Deep")
            LevelSlider("Corners", value: $appearance.corners, in: 0.3...1.4, low: "Sharp", high: "Round")
            Picker("Motion", selection: $appearance.motion) {
                Text("Off").tag(MotionLevel.off)
                Text("Subtle").tag(MotionLevel.subtle)
                Text("Full").tag(MotionLevel.full)
            }
            .pickerStyle(.segmented)
        }
    }

    private func swatch(_ name: String, color: Color, hex: String?) -> some View {
        let isSelected = appearance.accentHex == hex
        return Button {
            appearance.accentHex = hex
        } label: {
            Circle().fill(color.gradient).frame(width: 22, height: 22)
                .overlay {
                    if isSelected {
                        Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white)
                    }
                }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Picks a background color, or goes back to neutral.
private struct TintPicker: View {
    let title: String
    @Binding var hex: String?

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: Spacing.small) {
                if hex != nil { Button("Use Neutral") { hex = nil }.controlSize(.small) }
                ColorPicker(
                    title,
                    selection: Binding {
                        hex.flatMap(Color.init(hex:)) ?? Color(nsColor: .windowBackgroundColor)
                    } set: {
                        hex = $0.hex
                    }, supportsOpacity: false
                )
                .labelsHidden()
            }
        }
    }
}

/// Stands in for whatever is behind the window.
private struct Wallpaper: View {
    var body: some View {
        LinearGradient(colors: [.indigo, .pink, .orange], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

/// The background over a colorful wallpaper, drawn by the same code as the real windows.
private struct BackdropTile: View {
    @Environment(\.look) private var look
    let backdrop: Backdrop
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(spacing: Spacing.snug) {
                ZStack {
                    Wallpaper()
                    Pane(
                        shape: RoundedRectangle(cornerRadius: look.radius(Radius.small), style: .continuous),
                        fill: Look.Fill(backdrop: backdrop, density: look.window.density, tint: look.window.tint)
                    )
                    .padding(Spacing.small)
                }
                .frame(height: 64)
                .rounded(Radius.card)
                .overlay {
                    RoundedRectangle(cornerRadius: look.radius(Radius.card), style: .continuous)
                        .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 3)
                }
                Text(backdrop.title).font(.caption).foregroundStyle(isSelected ? .primary : .secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// A small island and window that follow every change on the page.
private struct AppearancePreview: View {
    @Environment(\.colorScheme) private var scheme
    let appearance: AppearanceSettings

    private var look: Look { appearance.look }

    var body: some View {
        ZStack(alignment: .top) {
            Wallpaper()
            HStack(alignment: .top, spacing: Spacing.large) {
                window
                island.environment(\.colorScheme, appearance.keepsIslandDark ? .dark : scheme)
            }
            .padding(.horizontal, Spacing.large)
        }
        .frame(height: 156)
        .rounded(Radius.card)
        .environment(\.look, look)
        .animation(look.motion.island(opens: true), value: appearance.values)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of a window and the island")
    }

    private var island: some View {
        let radius = look.radius(Radius.widget)
        return VStack(spacing: Spacing.small) {
            HStack(spacing: Spacing.small) {
                Image(systemName: "house.fill")
                Image(systemName: "doc.on.clipboard").foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "gearshape.fill").foregroundStyle(.secondary)
            }
            .font(.badge)
            sample("Now Playing", "music.note")
            sample("Calendar", "calendar")
        }
        .padding(Spacing.small)
        .frame(maxWidth: .infinity)
        .background {
            Pane(
                shape: UnevenRoundedRectangle(
                    bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous), fill: look.island)
        }
        .shadow(color: .black.opacity(min(0.35 * look.shadow, 1)), radius: 8, y: 4)
    }

    private var window: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            Text("Window").font(.headline)
            sample("Card", "rectangle.fill")
            HStack {
                Text("Action").font(.caption.weight(.semibold)).foregroundStyle(.white)
                    .padding(.horizontal, Spacing.medium).padding(.vertical, Spacing.tiny)
                    .background(.tint, in: .capsule)
                Text("Secondary text").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .floatingSurface(radius: Radius.widget)
        .shadow(color: .black.opacity(min(0.25 * look.shadow, 1)), radius: 8, y: 4)
        .padding(.top, Spacing.large)
    }

    private func sample(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.caption)
            .padding(Spacing.small)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(radius: Radius.control)
    }
}
