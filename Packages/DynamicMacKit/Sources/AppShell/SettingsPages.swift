import AppKit
import CaptureKit
import ClipboardKit
import DesignSystem
import DropletKit
import IslandKit
import PersistenceKit
import SwiftUI
import UniformTypeIdentifiers

struct GeneralPage: View {
    let container: AppContainer

    var body: some View {
        let login = container.loginItem
        Section {
            Toggle(
                "Open at login",
                isOn: Binding(get: { login.status != .disabled }, set: { login.setEnabled($0) }))
            if login.status == .needsApproval {
                LabeledContent("Allow DynamicMac in System Settings to finish.") {
                    Button("Open System Settings") { login.openSystemSettings() }
                }
            }
            if login.didFail {
                Text("macOS did not accept this change. Move the app to Applications and try again.")
                    .foregroundStyle(.secondary)
            }
        }
        .onAppear { login.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            login.refresh()
        }
        Section("Storage") {
            if let problem = container.problem {
                StatusCard(
                    title: problem.message, detail: problem.recovery, symbol: "exclamationmark.triangle.fill",
                    tint: .orange)
            } else {
                StatusCard(
                    title: "Storage is ready", detail: "Everything is stored on this Mac.",
                    symbol: "checkmark.circle.fill", tint: .green)
            }
            LabeledContent("Data folder") {
                Button("Show in Finder") { NSWorkspace.shared.open(container.dataDirectory) }
            }
        }
        Section { Button("Show Welcome Screen") { container.showOnboarding() } }
    }
}

struct IslandPage: View {
    let island: IslandManager

    var body: some View {
        @Bindable var settings = island.settings
        Section {
            Toggle("Open when the pointer rests on it", isOn: $settings.opensOnHover)
            Toggle("Show over full-screen apps", isOn: $settings.showsInFullScreen)
                .onChange(of: settings.showsInFullScreen) { island.settingsChanged() }
        } footer: {
            Text("When hover is off, click the island or use its shortcut.")
        }
        Section("Displays") {
            ForEach(island.displays) { display in
                Picker(
                    display.name,
                    selection: Binding {
                        settings.style(for: display.id)
                    } set: {
                        settings.setStyle($0, for: display.id)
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

struct ClipboardPage: View {
    let clipboard: ClipboardService
    @State private var usage: (clips: Int, bytes: Int)?
    @State private var newCategory = ""

    var body: some View {
        @Bindable var settings = clipboard.settings
        Section {
            Toggle("Save what I copy", isOn: $settings.isEnabled)
                .onChange(of: settings.isEnabled) { clipboard.refresh() }
            if clipboard.status == .blocked {
                Text(
                    "macOS is set to ask or refuse when DynamicMac reads the clipboard. To save copies automatically, allow it under Privacy & Security, Paste from Other Apps, in System Settings. Until then, use Save Current Copy Now in the menu."
                )
                .foregroundStyle(.secondary)
                Button("Check Again") { clipboard.refresh() }
            }
            Toggle("Show a notice after each copy", isOn: $settings.showsNotices)
        }
        Section {
            Toggle("Paste right away when I pick a clip", isOn: $settings.pastesDirectly)
                .onChange(of: settings.pastesDirectly) { _, isOn in
                    if isOn, !clipboard.canPaste { clipboard.requestPasteAccess() }
                }
            if settings.pastesDirectly, !clipboard.canPaste {
                LabeledContent("Allow DynamicMac under Accessibility in System Settings.") {
                    Button("Ask Again") { clipboard.requestPasteAccess() }
                }
            }
        } footer: {
            Text("Without this, picking a clip copies it and you press ⌘V yourself.")
        }
        Section("Keep") {
            Picker("Remove clips after", selection: $settings.retentionDays) {
                Text("1 day").tag(1)
                Text("7 days").tag(7)
                Text("30 days").tag(30)
                Text("90 days").tag(90)
                Text("1 year").tag(365)
                Text("Never").tag(0)
            }
            .onChange(of: settings.retentionDays) { clipboard.purge() }
            Picker("Largest item", selection: $settings.maxItemMegabytes) {
                ForEach([10, 25, 50, 100], id: \.self) { Text("\($0) MB").tag($0) }
            }
            LabeledContent("In use") {
                if let usage {
                    Text("\(usage.clips) clips, \(Int64(usage.bytes).formatted(.byteCount(style: .file)))")
                }
            }
            .task(id: clipboard.revision) { usage = try? await clipboard.store.usage() }
        }
        Section {
            ForEach(clipboard.categories) { category in
                LabeledContent(category.name) {
                    Button("Delete", systemImage: "minus.circle") { Task { await clipboard.deleteCategory(category) } }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                }
            }
            TextField("New category", text: $newCategory)
                .onSubmit {
                    let name = newCategory
                    newCategory = ""
                    Task { await clipboard.addCategory(name) }
                }
        } header: {
            Text("Categories")
        } footer: {
            Text(
                "Pinned, favorite and categorized clips are never removed automatically. Deleting a category keeps its clips."
            )
        }
    }
}

struct PrivacyPage: View {
    let clipboard: ClipboardService
    let dataDirectory: URL
    @State private var isConfirming = false

    var body: some View {
        @Bindable var settings = clipboard.settings
        Section {
            Toggle("Skip text that looks like a password, key or card number", isOn: $settings.skipsSecrets)
        } footer: {
            Text(
                "Copies that apps mark as private are always skipped. DynamicMac cannot recognize an ordinary password copied as plain text."
            )
        }
        Section {
            ForEach(settings.ignoredApps.sorted(by: { name($0) < name($1) }), id: \.self) { id in
                LabeledContent(name(id)) {
                    Button("Remove", systemImage: "minus.circle") { settings.ignoredApps.remove(id) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                }
            }
            Button("Add App…", action: addApp)
        } header: {
            Text("Never save copies from")
        }
        Section {
            Button("Erase Clipboard History…", role: .destructive) { isConfirming = true }
                .confirmationDialog("Erase the whole clipboard history?", isPresented: $isConfirming) {
                    Button("Erase Everything", role: .destructive) { Task { await clipboard.eraseAll() } }
                } message: {
                    Text("This includes pinned and favorite clips and saved screenshots. You cannot undo it.")
                }
        } footer: {
            Text(
                "The history is stored unencrypted in this Mac's user folder, like most apps' data. Turn on FileVault to protect it when the Mac is off. DynamicMac has no network access."
            )
        }
    }

    private func name(_ bundleID: String) -> String {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)?.deletingPathExtension().lastPathComponent
            ?? ClipboardSettings.defaultIgnoredApps[bundleID] ?? bundleID
    }

    private func addApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.directoryURL = .applicationDirectory
        guard panel.runModal() == .OK else { return }
        clipboard.settings.ignoredApps.formUnion(panel.urls.compactMap { Bundle(url: $0)?.bundleIdentifier })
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
        } footer: {
            Text("The text is read on this Mac.")
        }
        Section {
            Text("Use Copy Text from Screen in the menu, or its shortcut, and drag over any text you can see.")
        } footer: {
            Text("macOS asks for Screen Recording access the first time. The picture is read once and never saved.")
        }
    }
}

struct DropletsPage: View {
    let registry: DropletRegistry

    var body: some View {
        Section {
            ForEach(registry.droplets, id: \.info.id) { droplet in
                Toggle(
                    isOn: Binding {
                        registry.enabledIDs.contains(droplet.info.id)
                    } set: {
                        registry.setEnabled($0, droplet.info.id)
                    }
                ) {
                    Label {
                        Text(droplet.info.name)
                        Text(droplet.info.summary)
                    } icon: {
                        Image(systemName: droplet.info.symbol)
                    }
                }
            }
        } footer: {
            Text(
                "A Droplet that is off does no work. Calendar and Now Playing ask for permission when you first use them."
            )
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

struct AboutPage: View {
    let container: AppContainer

    var body: some View {
        Section {
            HStack(spacing: Spacing.medium) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                VStack(alignment: .leading) {
                    Text("DynamicMac").font(.title2.bold())
                    Text(
                        "Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–")"
                    )
                    .foregroundStyle(.secondary)
                }
            }
            if let url = URL(string: "https://github.com/sh-arman/DynamicMac") {
                Link("Source code on GitHub", destination: url)
            }
        } footer: {
            Text("Free and open source under the MIT license.")
        }
    }
}
