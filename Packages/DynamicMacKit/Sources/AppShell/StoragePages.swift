import AppKit
import CalculatorKit
import DesignSystem
import IslandKit
import NotesKit
import SwiftUI
import TrayKit

struct TrayPage: View {
    let container: AppContainer
    let tray: TrayService

    var body: some View {
        @Bindable var settings = tray.settings
        @Bindable var island = container.island.settings
        let isUsed = container.droplets.enabledIDs.contains("tray")
        Section {
            Toggle(
                "Show the tray in the island",
                isOn: Binding {
                    isUsed
                } set: {
                    container.droplets.setEnabled($0, "tray")
                })
            if isUsed { Toggle("Open it when a file comes near", isOn: $island.opensForFiles) }
        } footer: {
            Text("You can always drop files on the island itself.")
        }
        Section {
            Picker("Remove items after", selection: $settings.keepDays) {
                Text("Never").tag(0)
                Text("1 day").tag(1)
                Text("7 days").tag(7)
                Text("30 days").tag(30)
            }
            ClearTrayButton(tray: tray)
        } footer: {
            Text(
                "Old items leave the next time the tray opens. Pinned items stay. Your own files are never deleted. Text and pictures you dropped exist only in the tray, so they are deleted with their item."
            )
        }
    }
}

struct NotesPage: View {
    let container: AppContainer
    let notes: NotesService

    var body: some View {
        @Bindable var settings = notes.settings
        Section {
            Toggle(
                isOn: Binding {
                    container.droplets.enabledIDs.contains("notes")
                } set: {
                    container.droplets.setEnabled($0, "notes")
                }
            ) {
                Text("Show Notes in the island")
                Text("Turning this off keeps your notes.")
            }
            Picker("Order", selection: $settings.order) { ForEach(NoteOrder.allCases) { Text($0.rawValue).tag($0) } }
            Picker("Text size", selection: $settings.size) { ForEach(NoteSize.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented)
        } footer: {
            Text("Pinned notes always come first.")
        }
        Section {
            LabeledContent("Saved notes") { Text(notes.notes.count, format: .number) }
            DeleteNotesButton(notes: notes)
        } footer: {
            Text(
                "Write #word to tag a note. Notes are saved as you type, only on this Mac. They are not encrypted, so don't keep passwords here."
            )
        }
    }
}

private struct DeleteNotesButton: View {
    let notes: NotesService
    @State private var isConfirming = false

    var body: some View {
        Button("Delete All Notes…", role: .destructive) { isConfirming = true }
            .disabled(notes.notes.isEmpty)
            .task { await notes.load() }
            .confirmationDialog("Delete all notes?", isPresented: $isConfirming) {
                Button("Delete All Notes", role: .destructive) { Task { await notes.removeAll() } }
            } message: {
                Text("Pinned notes are deleted too. This cannot be undone.")
            }
    }
}

struct CalculatorPage: View {
    let container: AppContainer
    let calculator: Calculator

    var body: some View {
        @Bindable var settings = calculator.settings
        Section {
            Toggle(
                "Show the calculator in the island",
                isOn: Binding {
                    container.droplets.enabledIDs.contains("calculator")
                } set: {
                    container.droplets.setEnabled($0, "calculator")
                })
            LabeledContent("Larger, in a window") { Button("Open Calculator") { container.openMain(.calculator) } }
        }
        Section {
            Toggle("Scientific keys", isOn: $settings.isScientific)
            Picker("Angles", selection: $settings.usesDegrees) {
                Text("Degrees").tag(true)
                Text("Radians").tag(false)
            }
            .pickerStyle(.segmented)
        } footer: {
            Text("You can also type a formula, such as 2 × (3 + sin 30), there or in the command search.")
        }
        Section {
            Toggle("Keep the history after quitting", isOn: $settings.keepsHistory)
                .onChange(of: settings.keepsHistory) { calculator.saveHistory() }
            Button("Clear History", role: .destructive) { calculator.clearHistory() }.disabled(!calculator.hasHistory)
        } footer: {
            Text("The last 50 results, only on this Mac.")
        }
    }
}

struct StoragePage: View {
    let container: AppContainer
    let storage: AppContainer.Storage
    @State private var usage: (clips: Int, bytes: Int)?
    @State private var total: Int?

    var body: some View {
        let clipboard = storage.clipboard
        Section {
            LabeledContent("Clipboard history") { if let usage { Text(usage.clips, usage.bytes) } }
            LabeledContent("File tray") { Text("\(storage.tray.items.count) items") }
            LabeledContent("Notes") { Text(storage.notes.notes.count, format: .number) }
            LabeledContent("All data") {
                if let total { Text(Int64(total), format: .byteCount(style: .file, spellsOutZero: false)) }
            }
            LabeledContent("Data folder") {
                Button("Show in Finder") { NSWorkspace.shared.open(container.dataDirectory) }
            }
        } header: {
            Text("On this Mac")
        } footer: {
            Text(
                "The data is not encrypted by DynamicMac, like most apps' data. Turn on FileVault to protect it when the Mac is off."
            )
        }
        .task(id: clipboard.revision) {
            usage = try? await clipboard.store.usage()
            total = await Self.size(of: container.dataDirectory)
        }
        Section {
            EraseHistoryButton(clipboard: clipboard)
            ClearTrayButton(tray: storage.tray)
            DeleteNotesButton(notes: storage.notes)
            Button("Clear Calculator History", role: .destructive) { container.tools.calculator.clearHistory() }
                .disabled(!container.tools.calculator.hasHistory)
        } header: {
            Text("Delete")
        } footer: {
            Text("How long clips stay, and how much space they may use, is under Clipboard.")
        }
    }

    @concurrent private nonisolated static func size(of folder: URL) async -> Int {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey]
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: Array(keys))
        var total = 0
        while let file = files?.nextObject() as? URL {
            total += (try? file.resourceValues(forKeys: keys))?.totalFileAllocatedSize ?? 0
        }
        return total
    }
}

private struct ClearTrayButton: View {
    let tray: TrayService
    @State private var isConfirming = false

    var body: some View {
        Button("Clear File Tray…", role: .destructive) { isConfirming = true }
            .disabled(tray.items.isEmpty)
            .task { await tray.reload() }
            .confirmationDialog("Clear the file tray?", isPresented: $isConfirming) {
                Button("Clear Tray", role: .destructive) { Task { await tray.clear() } }
            } message: {
                Text(
                    "Pinned items stay. Your own files stay where they are. Text and pictures you dropped exist only in the tray, so they are deleted."
                )
            }
    }
}
