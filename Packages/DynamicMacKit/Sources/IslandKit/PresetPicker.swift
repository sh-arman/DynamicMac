import DesignSystem
import SwiftUI

/// The presets as small drawings of the open island.
public struct PresetPicker: View {
    private let island: IslandManager
    @State private var isNaming = false
    @State private var name = ""
    @State private var couldNotSave = false

    public init(island: IslandManager) {
        self.island = island
    }

    public var body: some View {
        let current = island.currentPreset
        VStack(alignment: .leading, spacing: Spacing.medium) {
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.small), count: 7),
                spacing: Spacing.small
            ) {
                ForEach(island.presets) { preset in
                    let isOwn = island.settings.savedPresets.contains(preset)
                    PresetTile(island: island, preset: preset, isSelected: preset == current) { island.apply(preset) }
                        .contextMenu {
                            if isOwn { Button("Delete “\(preset.name)”") { island.deletePreset(preset) } }
                        }
                        .overlay(alignment: .topTrailing) {
                            if isOwn {
                                IconButton("Delete \(preset.name)", symbol: "xmark") { island.deletePreset(preset) }
                            }
                        }
                }
                if current == nil {
                    PresetTile(island: island, preset: island.arrangement, isSelected: true) {}
                } else if let own = island.settings.ownPreset {
                    PresetTile(island: island, preset: own, isSelected: false) { island.apply(own) }
                }
            }
            if current == nil {
                Button("Save as Preset…") { isNaming = true }
            }
        }
        .alert("Name this preset", isPresented: $isNaming) {
            TextField("Name", text: $name)
            Button("Save") {
                couldNotSave = !island.savePreset(named: name)
                name = ""
            }
            Button("Cancel", role: .cancel) { name = "" }
        }
        .alert("The preset was not saved", isPresented: $couldNotSave) {
            Button("OK") {}
        } message: {
            Text(
                "Choose a name that is not one of the built-in presets. You can keep up to \(IslandManager.presetLimit) of your own."
            )
        }
    }
}

private struct PresetTile: View {
    let island: IslandManager
    let preset: IslandPreset
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(spacing: Spacing.snug) {
                sketch
                    .frame(maxWidth: .infinity)
                    .frame(height: 60, alignment: .top)
                    .background(.primary.opacity(0.06))
                    .rounded(Radius.card)
                    .overlay {
                        RoundedRectangle(cornerRadius: Radius.card, style: .continuous)
                            .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 2)
                    }
                Text(preset.name).font(.caption2).lineLimit(1).foregroundStyle(isSelected ? .primary : .secondary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Preset \(preset.name)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var sketch: some View {
        let places = WidgetGrid.places(island.cards(of: preset)).filter { $0.row < 2 * preset.rows }
        let (width, unit, gap) = (preset.width / 12, 1.8, 1.6)
        let column = (width - 6 - 2 * gap) / 3
        let rows = Double(min(WidgetGrid.units(places), 2 * preset.rows))
        return ZStack(alignment: .topLeading) {
            IslandShape(topRadius: 0, bottomRadius: 6 * preset.corners, flare: 3).fill(.black).padding(.horizontal, -3)
            ForEach(places.indices, id: \.self) { index in
                let place = places[index]
                let units = Double(min(place.card.units, 2 * preset.rows - place.row))
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(.white.opacity(0.3))
                    .frame(
                        width: Double(place.card.columns) * (column + gap) - gap, height: units * (unit + gap) - gap
                    )
                    .offset(
                        x: 3 + Double(place.column) * (column + gap), y: 8 + Double(place.row) * (unit + gap))
            }
        }
        .frame(width: width, height: 11 + max(rows, 4) * (unit + gap) - gap, alignment: .topLeading)
    }
}
