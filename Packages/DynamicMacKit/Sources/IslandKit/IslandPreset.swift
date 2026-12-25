import DropletKit
import Foundation

/// A size, a spacing and a set of features under one name. Delays, speed and place stay as they are.
public nonisolated struct IslandPreset: Codable, Equatable, Identifiable, Sendable {
    public var name: String
    var width: Double = 720
    var rows = 4
    var spacing = 10.0
    var corners = 1.0
    var activityCount = 2
    /// Tabs and cards, in order.
    var modules: [String]
    /// Widths that differ from the original.
    var columns: [String: Int] = [:]

    public var id: String { name }

    private static let common = ["clipboard", "tray", "notes", "calculator", "screenText", "awake"]

    public static let balanced = IslandPreset(
        name: "Balanced", modules: common + ["music", "calendar", "system", "timer", "battery", "downloads"])

    public static let builtIn = [
        IslandPreset(
            name: "Minimal", width: 560, rows: 2, activityCount: 1, modules: ["awake", "music", "battery"],
            columns: ["music": 2]),
        IslandPreset(name: "Compact", width: 660, rows: 2, modules: common + ["calendar", "timer", "battery"]),
        balanced,
        IslandPreset(
            name: "Overview", modules: common + ["calendar", "mail", "system"], columns: ["mail": 2, "system": 2]),
        IslandPreset(
            name: "Expanded", width: 880, rows: 6,
            modules: common + ["music", "calendar", "system", "timer", "battery", "mail", "apps", "downloads"]),
        IslandPreset(
            name: "Music Focus", width: 640, rows: 2, corners: 1.2, activityCount: 1, modules: common + ["music"],
            columns: ["music": 3]),
        IslandPreset(
            name: "Productivity", width: 800, modules: common + ["calendar", "timer", "mail", "apps", "downloads"],
            columns: ["calendar": 2]),
    ]

    func hasSameContent(as other: IslandPreset) -> Bool {
        var copy = other
        copy.name = name
        return copy == self
    }
}

extension IslandManager {
    public static let presetLimit = 12

    /// How the island is arranged now.
    public var arrangement: IslandPreset {
        let values = settings.values
        return complete(
            IslandPreset(
                name: "Custom", width: values.width, rows: values.rows, spacing: values.spacing,
                corners: values.corners, activityCount: values.activityCount,
                modules: (registry.pages + registry.buttons + registry.widgets).map(\.info.id),
                columns: registry.columns))
    }

    public var presets: [IslandPreset] { IslandPreset.builtIn + settings.savedPresets }

    /// The preset in use, unless the user has changed something since.
    public var currentPreset: IslandPreset? {
        let current = arrangement
        return presets.first { complete($0).hasSameContent(as: current) }
    }

    /// An arrangement that is not a preset is kept, so the user can go back to it.
    public func apply(_ preset: IslandPreset) {
        if currentPreset == nil { settings.ownPreset = arrangement }
        var values = settings.values
        values.width = preset.width
        values.rows = preset.rows
        values.spacing = preset.spacing
        values.corners = preset.corners
        values.activityCount = preset.activityCount
        settings.values = values
        registry.arrange(preset.modules, columns: preset.columns)
    }

    /// Saves the arrangement in use. An own preset with the same name is replaced.
    @discardableResult public func savePreset(named name: String) -> Bool {
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(30))
        let reserved = IslandPreset.builtIn.map(\.name) + [arrangement.name]
        guard !name.isEmpty, !reserved.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else {
            return false
        }
        var preset = arrangement
        preset.name = name
        var saved = settings.savedPresets
        if let index = saved.firstIndex(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            saved[index] = preset
        } else {
            guard saved.count < Self.presetLimit else { return false }
            saved.append(preset)
        }
        settings.savedPresets = saved
        return true
    }

    public func deletePreset(_ preset: IslandPreset) { settings.savedPresets.removeAll { $0.id == preset.id } }

    /// The settings and features of a new installation.
    public func reset() {
        settings.reset()
        registry.reset()
        arrange()
    }

    /// The original features and places, without touching other settings.
    public func arrange() { registry.arrange(IslandPreset.balanced.modules, columns: [:]) }

    /// Two presets are the same if the island looks the same. So this leaves out features that do not exist here,
    /// puts cards last, and lists the width of every card.
    private func complete(_ preset: IslandPreset) -> IslandPreset {
        let used = preset.modules.compactMap { id in registry.droplets.first { $0.info.id == id }?.info }
        let widgets = used.filter { $0.placement == .widget }
        var preset = preset
        preset.modules = ([.page, .button].flatMap { place in used.filter { $0.placement == place } } + widgets).map(
            \.id)
        preset.columns = Dictionary(
            uniqueKeysWithValues: widgets.map { ($0.id, preset.columns[$0.id] ?? ($0.startsWide ? 2 : 1)) })
        return preset
    }

    /// What the preset puts on Home.
    func cards(of preset: IslandPreset) -> [WidgetGrid.Card] {
        let preset = complete(preset)
        return preset.modules
            .compactMap { id in registry.droplets.first { $0.info.id == id && $0.info.placement == .widget }?.info }
            .map { WidgetGrid.Card($0, columns: preset.columns[$0.id] ?? 1, rows: preset.rows) }
    }
}
