import ClipboardKit
import DesignSystem
import PersistenceKit
import SwiftUI

struct ClipboardPage: View {
    /// A new limit that would remove clips, so the user has to agree first.
    private struct Limits {
        let days: Int
        let megabytes: Int
        let excess: Int
    }

    let clipboard: ClipboardService
    @State private var usage: (clips: Int, bytes: Int)?
    @State private var newCategory = ""
    @State private var pending: Limits?

    var body: some View {
        @Bindable var settings = clipboard.settings
        Section {
            Toggle("Save what I copy", isOn: $settings.isEnabled)
                .onChange(of: settings.isEnabled) { clipboard.refresh() }
            switch clipboard.status {
            case .off: EmptyView()
            case .watching:
                LabeledContent("Saving new copies") { PauseMenu("Pause", clipboard: clipboard).fixedSize() }
            case .paused:
                LabeledContent("Paused") { Button("Resume") { clipboard.resume() } }
            case .blocked:
                Text(
                    "macOS does not let DynamicMac read the clipboard. Allow it under Privacy & Security, Paste from Other Apps, in System Settings."
                )
                .foregroundStyle(.secondary)
                Button("Check Again") { clipboard.refresh() }
            }
        }
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)], alignment: .leading) {
                ForEach(ClipKind.allCases, id: \.self) { kind in
                    Toggle(isOn: isSaved(kind)) { Label(kind.title, systemImage: kind.symbol) }
                        .toggleStyle(.checkbox)
                }
            }
        } header: {
            Text("Kinds to save")
        } footer: {
            Text("Save Current Copy Now in the menu saves every kind. Apps to ignore are under Privacy.")
        }
        Section {
            Picker("Remove clips after", selection: limit(\.retentionDays)) {
                Text("1 day").tag(1)
                Text("7 days").tag(7)
                Text("30 days").tag(30)
                Text("90 days").tag(90)
                Text("1 year").tag(365)
                Text("Never").tag(0)
            }
            Picker("Largest history", selection: limit(\.maxHistoryMegabytes)) {
                Text("250 MB").tag(250)
                Text("500 MB").tag(500)
                Text("1 GB").tag(1000)
                Text("5 GB").tag(5000)
                Text("No limit").tag(0)
            }
            Picker("Largest item", selection: $settings.maxItemMegabytes) {
                ForEach([10, 25, 50, 100], id: \.self) { Text("\($0) MB").tag($0) }
            }
            LabeledContent("In use") { if let usage { Text(usage.clips, usage.bytes) } }
                .task(id: clipboard.revision) { usage = try? await clipboard.store.usage() }
            EraseHistoryButton(clipboard: clipboard)
        } header: {
            Text("Keep")
        } footer: {
            Text("The oldest clips go first. Pinned, favorite and categorized clips always stay and do not count.")
        }
        .confirmationDialog(
            "Remove \(pending?.excess ?? 0) older clips now?",
            isPresented: Binding {
                pending != nil
            } set: {
                if !$0 { pending = nil }
            }, presenting: pending
        ) { limits in
            Button("Remove Clips", role: .destructive) { apply(limits) }
        } message: { _ in
            Text("They are over the new limit. You cannot undo it.")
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
            Toggle("Keep the last search when I open the clipboard page again", isOn: $settings.keepsSearch)
        } header: {
            Text("Choosing a clip")
        } footer: {
            Text("Without pasting right away, picking a clip copies it and you press ⌘V yourself.")
        }
        Section {
            ForEach(clipboard.categories) { category in
                LabeledContent(category.name) {
                    Button("Delete \(category.name)", systemImage: "minus.circle") {
                        Task { await clipboard.deleteCategory(category) }
                    }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.borderless)
                    .help("Delete this category")
                }
            }
            HStack {
                TextField("New category", text: $newCategory, prompt: Text("New category"))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(addCategory)
                Button("Add", action: addCategory).disabled(newCategory.allSatisfy(\.isWhitespace))
            }
        } header: {
            Text("Categories")
        } footer: {
            Text("Deleting a category keeps its clips.")
        }
    }

    private func addCategory() {
        let name = newCategory
        newCategory = ""
        Task { await clipboard.addCategory(name) }
    }

    private func isSaved(_ kind: ClipKind) -> Binding<Bool> {
        Binding {
            !clipboard.settings.skippedKinds.contains(kind)
        } set: {
            if $0 {
                clipboard.settings.skippedKinds.remove(kind)
            } else {
                clipboard.settings.skippedKinds.insert(kind)
            }
        }
    }

    private func limit(_ path: WritableKeyPath<ClipboardPreferences, Int>) -> Binding<Int> {
        Binding {
            clipboard.settings.values[keyPath: path]
        } set: { value in
            var values = clipboard.settings.values
            values[keyPath: path] = value
            let (days, megabytes) = (values.retentionDays, values.maxHistoryMegabytes)
            Task {
                let limits = Limits(
                    days: days, megabytes: megabytes,
                    excess: await clipboard.excess(days: days, megabytes: megabytes))
                if limits.excess > 0 { pending = limits } else { apply(limits) }
            }
        }
    }

    private func apply(_ limits: Limits) {
        clipboard.settings.retentionDays = limits.days
        clipboard.settings.maxHistoryMegabytes = limits.megabytes
        clipboard.purge()
    }
}

extension Text {
    /// "120 clips, 34 MB"
    init(_ clips: Int, _ bytes: Int) {
        self.init("\(clips) clips, \(Int64(bytes).formatted(.byteCount(style: .file, spellsOutZero: false)))")
    }
}

struct PauseMenu: View {
    let title: String
    let clipboard: ClipboardService

    init(_ title: String, clipboard: ClipboardService) {
        self.title = title
        self.clipboard = clipboard
    }

    var body: some View {
        Menu(title) {
            Button("For 5 Minutes") { clipboard.pause(for: 300) }
            Button("For 1 Hour") { clipboard.pause(for: 3600) }
            Button("Until I Resume") { clipboard.pause(for: nil) }
        }
    }
}

struct EraseHistoryButton: View {
    let clipboard: ClipboardService
    @State private var isConfirming = false

    var body: some View {
        Button("Erase Clipboard History…", role: .destructive) { isConfirming = true }
            .confirmationDialog("Erase the whole clipboard history?", isPresented: $isConfirming) {
                Button("Erase Everything", role: .destructive) { Task { await clipboard.eraseAll() } }
            } message: {
                Text("This includes pinned and favorite clips and saved screenshots. You cannot undo it.")
            }
    }
}
