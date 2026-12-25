import CaptureKit
import DesignSystem
import SwiftUI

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
            Text(
                "Find Copy Text from Screen in Command Search, or use its shortcut, and drag over any text you can see."
            )
        } footer: {
            Text("macOS asks for Screen Recording access the first time. The picture is read once and never saved.")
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
