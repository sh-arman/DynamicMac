import CaptureKit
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
            Toggle("Swipe with two fingers", isOn: $settings.usesSwipes)
            Toggle("Show over full-screen apps", isOn: $settings.showsInFullScreen)
                .onChange(of: settings.showsInFullScreen) { island.settingsChanged() }
        } footer: {
            Text(
                "When hover is off, click the island or use its shortcut. Swipe down on it to open, up to close, and sideways for the next tab or activity."
            )
        }
        Section("Displays") {
            ForEach(island.displays) { display in
                Picker(
                    display.name,
                    selection: Binding {
                        settings.values.style(for: display.id)
                    } set: {
                        settings.values.setStyle($0, for: display.id)
                        island.settingsChanged()
                    }
                ) {
                    Text(display.hasNotch ? "In the notch" : "Automatic").tag(IslandStyle.automatic)
                    Text("Floating").tag(IslandStyle.floating)
                    Text("Off").tag(IslandStyle.off)
                }
            }
        }
    }
}

struct CapturePage: View {
    let settings: CaptureSettings
    let screenshots: ScreenshotFolder

    var body: some View {
        @Bindable var settings = settings
        Section {
            LabeledContent("Screenshot folder") {
                HStack {
                    if let url = screenshots.url {
                        Text(url.lastPathComponent).foregroundStyle(.secondary)
                        Button("Stop") { screenshots.forget() }
                    }
                    Button(screenshots.url == nil ? "Choose…" : "Change…") { screenshots.choose() }
                }
            }
            if settings.screenshotFolder != nil, screenshots.url == nil {
                Text("The folder you picked is no longer available. Choose it again.").foregroundStyle(.orange)
            }
        } footer: {
            Text("New images in this folder are added to your history. Images that are already there are left alone.")
        }
        Section {
            Toggle("Make text in images searchable", isOn: $settings.recognizesText)
            Picker("Language of the text", selection: $settings.language) {
                Text("Automatic").tag(String?.none)
                Divider()
                ForEach(TextRecognizer.languages, id: \.self) { code in
                    Text(Locale.current.localizedString(forIdentifier: code) ?? code).tag(Optional(code))
                }
            }
        } header: {
            Text("Text in images")
        } footer: {
            Text("The text is read on this Mac. The language also applies to Copy Text from Screen, and to new images.")
        }
        Section {
            Text("Use Copy Text from Screen in the menu, or its shortcut, and drag over any text you can see.")
        } footer: {
            Text("macOS asks for Screen Recording access the first time. The picture is read once and never saved.")
        }
    }
}

struct LayoutPage: View {
    let registry: DropletRegistry
    let island: IslandManager

    var body: some View {
        Section {
            LayoutEditor(registry: registry).padding(.vertical, Spacing.tiny)
        } footer: {
            Text("Drag features to add, remove and reorder them. A feature that is not in the island does no work.")
        }
        Section {
            LabeledContent("You can also arrange it in the island itself.") {
                Button("Edit in Island") { island.edit() }
            }
        }
    }
}

struct ShortcutsPage: View {
    let model: ShortcutModel

    var body: some View {
        Section {
            ForEach(AppCommand.allCases) { command in
                LabeledContent(command.title) { ShortcutRecorder(command: command, model: model) }
            }
        } footer: {
            Text("Shortcuts work in every app. Use ⌘ or ⌃ with another key.")
        }
    }
}
