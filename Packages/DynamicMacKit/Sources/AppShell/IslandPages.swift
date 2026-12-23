import DesignSystem
import DropletKit
import IslandKit
import SwiftUI

struct IslandPage: View {
    let island: IslandManager

    var body: some View {
        @Bindable var settings = island.settings
        Section {
            Toggle("Open when the pointer rests on it", isOn: $settings.opensOnHover)
            if settings.opensOnHover {
                LevelSlider(
                    "Wait before opening", value: $settings.openDelay, in: 0.06...0.6, low: "Short", high: "Long")
            }
            LevelSlider("Wait before closing", value: $settings.closeDelay, in: 0...3, low: "None", high: "Long")
            LevelSlider("Speed of the animation", value: $settings.speed, in: 0.5...2, low: "Slow", high: "Fast")
            Toggle("Swipe with two fingers", isOn: $settings.usesSwipes)
        } header: {
            Text("Opening and closing")
        } footer: {
            Text(
                "When hover is off, click the island or use its shortcut. Swipe down on it to open, up to close, and sideways for the next tab or activity."
            )
        }
        Section {
            Picker("Beside the closed island", selection: $settings.activityCount) {
                Text("Nothing").tag(0)
                Text("One activity").tag(1)
                Text("Two activities").tag(2)
            }
            Toggle("Show over full-screen apps", isOn: $settings.showsInFullScreen)
        } header: {
            Text("Closed island")
        } footer: {
            Text("Activities are a running timer, what plays, the next meeting, downloads and unread mail.")
        }
        Section {
            ForEach(island.displays) { display in
                Picker(
                    display.name,
                    selection: Binding {
                        settings.values.style(for: display.id)
                    } set: {
                        settings.values.setStyle($0, for: display.id)
                    }
                ) {
                    Text(display.hasNotch ? "In the notch" : "Automatic").tag(IslandStyle.automatic)
                    Text("Floating").tag(IslandStyle.floating)
                    Text("Off").tag(IslandStyle.off)
                }
            }
        } header: {
            Text("Displays")
        }
        Section {
            Picker("Position", selection: $settings.alignment) {
                Text("Left").tag(IslandAlignment.leading)
                Text("Center").tag(IslandAlignment.center)
                Text("Right").tag(IslandAlignment.trailing)
            }
            .pickerStyle(.segmented)
            LevelSlider(
                "Distance from the top", value: $settings.offset, in: IslandMetrics.offsets, low: "None", high: "Far")
        } header: {
            Text("Floating island")
        } footer: {
            Text("An island in the notch always stays there.")
        }
    }
}

struct LayoutPage: View {
    let container: AppContainer
    @State private var showsChanges = false
    @State private var isRestoring = false

    private var island: IslandManager { container.island }

    var body: some View {
        @Bindable var settings = island.settings
        Section {
            PresetPicker(island: island).padding(.vertical, Spacing.tiny)
        } header: {
            Text("1. Choose a layout")
        } footer: {
            Text("Each one sets the size and the features. Your own arrangement is kept as Custom.")
        }
        .onChange(of: island.arrangement) { if showsChanges { island.preview() } }
        Section {
            LayoutEditor(registry: container.droplets, rows: settings.rows) { id in
                Self.pages[id].map { page in { container.settingsPage = page } }
            }
            .padding(.vertical, Spacing.tiny)
        } header: {
            Text("2. Choose what goes where")
        } footer: {
            Text(
                "The dark picture is your open island. Drag a feature from the list above onto a place to put it there, or to the edge of a place to add it beside. The arrows on each place do the same with a click. A feature that is not in the island does no work."
            )
        }
        Section("3. Adjust the size") {
            LevelSlider("Width", value: $settings.width, in: IslandMetrics.widths, low: "Narrow", high: "Wide")
            LevelSlider(
                "Height",
                value: Binding {
                    Double(settings.rows)
                } set: {
                    settings.rows = Int($0.rounded())
                }, in: Double(IslandMetrics.heights.lowerBound)...Double(IslandMetrics.heights.upperBound), low: "Low",
                high: "Tall")
            LevelSlider(
                "Space between cards", value: $settings.spacing, in: IslandMetrics.spacings, low: "Tight", high: "Airy")
            LevelSlider("Corners", value: $settings.corners, in: 0.3...1.4, low: "Sharp", high: "Round")
        }
        Section {
            Toggle("Open the island for a moment after each change", isOn: $showsChanges)
            LabeledContent("You can also arrange it in the island itself.") {
                Button("Edit in Island") { island.edit() }
            }
            Button("Restore Defaults…") { isRestoring = true }
                .confirmationDialog("Restore the original island?", isPresented: $isRestoring) {
                    Button("Restore Defaults", role: .destructive) { island.reset() }
                } message: {
                    Text("This resets everything under Island and Layout, and removes your saved presets.")
                }
        }
    }

    private static let pages: [String: SettingsView.Page] = [
        "clipboard": .clipboard, "calendar": .calendar, "mail": .mail, "music": .music,
        "tray": .fileTray, "notes": .notes, "calculator": .calculator, "timer": .tools, "battery": .tools,
        "system": .system, "downloads": .downloads,
    ]
}
