import DesignSystem
import DropletKit
import PersistenceKit
import SwiftUI

public final class NotesDroplet: Droplet {
    public let info = DropletInfo(
        id: "notes", name: "Notes", symbol: "note.text", summary: "Quick notes, saved only on this Mac.",
        placement: .page)
    private let service: NotesService

    public init(service: NotesService) {
        self.service = service
    }

    public func start() { Task { await service.load() } }
    public func stop() {}
    public func makeView() -> AnyView { AnyView(NotesView(service: service)) }
}

/// All notes and one of them, in the island and in the main window.
public struct NotesView: View {
    private let service: NotesService
    private let isWindow: Bool
    @State private var isNamingFolder = false
    @State private var folderName = ""
    @Environment(\.takeKeyboard) private var takeKeyboard
    @FocusState private var isWriting: Bool

    public init(service: NotesService, isWindow: Bool = false) {
        self.service = service
        self.isWindow = isWindow
    }

    public var body: some View {
        @Bindable var service = service
        HStack(spacing: Spacing.small) {
            VStack(alignment: .leading, spacing: Spacing.snug) {
                HStack(spacing: 0) {
                    filter
                    Spacer(minLength: 0)
                    IconButton("New Note", symbol: "square.and.pencil", action: add)
                }
                if service.notes.count > 1 || !service.query.isEmpty {
                    TextField("Search notes", text: $service.query)
                        .textFieldStyle(.plain).font(.control)
                        .padding(.horizontal, Spacing.small).frame(height: 24)
                        .background(.primary.opacity(0.07), in: .capsule)
                        .simultaneousGesture(TapGesture().onEnded { takeKeyboard() })
                }
                ScrollView {
                    if service.found.isEmpty, !service.notes.isEmpty {
                        Text("Nothing found").font(.detail).foregroundStyle(.secondary).padding(Spacing.small)
                    }
                    LazyVStack(spacing: Spacing.hair) {
                        ForEach(service.found) { note in
                            NoteRow(note: note, isSelected: note.id == service.selected?.id) {
                                service.selectedID = note.id
                            }
                        }
                    }
                }
                .scrollIndicators(.never)
            }
            .padding(Spacing.small)
            .frame(width: isWindow ? 240 : 210)
            .cardSurface(radius: Radius.widget)
            Group {
                if let note = service.selected {
                    editor(note)
                } else {
                    VStack(spacing: 0) {
                        EmptyMessage(
                            "No notes yet", detail: "Write down what you want to remember. Notes stay on this Mac.",
                            symbol: "note.text"
                        )
                        .fixedSize(horizontal: false, vertical: true)
                        Button("New Note", action: add).quietButton().padding(.top, Spacing.medium)
                        undo.padding(.top, Spacing.small)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .cardSurface(radius: Radius.widget)
        }
        .alert("New Folder", isPresented: $isNamingFolder) {
            TextField("Name", text: $folderName)
            Button("Move Note") { if let note = service.selected { service.move(note.id, to: folderName) } }
            Button("Cancel", role: .cancel) {}
        }
        .onDisappear {
            service.finish()
            Task { await service.flush() }
        }
    }

    private func editor(_ note: Note) -> some View {
        VStack(alignment: .leading, spacing: Spacing.tiny) {
            HStack(spacing: Spacing.hair) {
                if service.hasProblem {
                    Text("This note could not be saved").font(.detail).foregroundStyle(.orange)
                } else if service.deleted == nil {
                    Text(note.changedAt, format: .dateTime.day().month().hour().minute())
                        .font(.detail).foregroundStyle(.secondary)
                }
                undo
                Spacer(minLength: 0)
                IconButton(
                    service.isReading ? "Edit" : "Show Formatted", symbol: service.isReading ? "pencil" : "textformat",
                    isSelected: service.isReading
                ) { service.isReading.toggle() }
                IconButton("Insert Copied Text", symbol: "doc.on.clipboard") { service.insertCopy() }
                folderMenu(note)
                IconButton(note.isPinned ? "Unpin Note" : "Pin Note", symbol: note.isPinned ? "pin.fill" : "pin") {
                    service.togglePin(note.id)
                }
                IconButton("Copy Note", symbol: "doc.on.doc") { service.copy(note) }
                    .disabled(note.isEmpty)
                IconButton("Delete Note", symbol: "trash") { service.delete(note) }
            }
            .frame(height: 24)
            if service.isReading {
                MarkdownView(text: note.body, size: service.settings.size.points) { service.write($0, in: note.id) }
                    .id(note.id)
            } else {
                writer(note)
            }
        }
        .padding(Spacing.medium)
    }

    private func writer(_ note: Note) -> some View {
        TextEditor(
            text: Binding {
                note.body
            } set: {
                service.write($0, in: note.id)
            }
        )
        .font(.system(size: service.settings.size.points))
        .scrollContentBackground(.hidden)
        .focused($isWriting)
        .overlay(alignment: .topLeading) {
            if note.body.isEmpty {
                Text("Write a note…")
                    .font(.system(size: service.settings.size.points))
                    .foregroundStyle(.tertiary)
                    // Where the text view starts its text.
                    .padding(.leading, 5)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityLabel("Note")
        // Another note must not inherit the cursor and the undo steps of this one.
        .id(note.id)
    }

    private var filter: some View {
        Menu {
            Picker("Show", selection: Bindable(service).filter) {
                Text("All Notes").tag(NoteFilter.all)
                if !service.folders.isEmpty {
                    Section("Folders") {
                        ForEach(service.folders, id: \.self) { Text($0).tag(NoteFilter.folder($0)) }
                    }
                }
                if !service.tags.isEmpty {
                    Section("Tags") { ForEach(service.tags, id: \.self) { Text("#\($0)").tag(NoteFilter.tag($0)) } }
                }
            }
            .pickerStyle(.inline).labelsHidden()
        } label: {
            Text(filterName).font(.cardTitle)
        }
        .menuStyle(.button).buttonStyle(.plain).fixedSize(horizontal: false, vertical: true)
        .padding(.leading, Spacing.small)
        .accessibilityLabel("Shown notes: \(filterName)")
    }

    private var filterName: String {
        switch service.filter {
        case .all: "All Notes"
        case .folder(let name): name
        case .tag(let tag): "#\(tag)"
        }
    }

    private func folderMenu(_ note: Note) -> some View {
        Menu {
            Picker(
                "Folder",
                selection: Binding {
                    note.folder
                } set: {
                    service.move(note.id, to: $0)
                }
            ) {
                Text("No Folder").tag("")
                ForEach(service.folders, id: \.self) { Text($0).tag($0) }
            }
            .pickerStyle(.inline).labelsHidden()
            // The island cannot show a window that asks for a name.
            if isWindow {
                Button("New Folder…") {
                    folderName = ""
                    isNamingFolder = true
                }
            }
        } label: {
            Image(systemName: note.folder.isEmpty ? "folder" : "folder.fill").font(.control)
                .frame(width: 28, height: 24).contentShape(.rect)
        }
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        .foregroundStyle(.secondary)
        .help(note.folder.isEmpty ? "Folder" : "Folder: \(note.folder)")
        .accessibilityLabel(note.folder.isEmpty ? "Folder" : "Folder \(note.folder)")
    }

    @ViewBuilder private var undo: some View {
        if service.deleted != nil {
            Text("Note deleted").font(.detail).foregroundStyle(.secondary)
            Button("Undo") { service.restore() }.quietButton().controlSize(.small)
        }
    }

    private func add() {
        service.add()
        takeKeyboard()
        // The editor appears first.
        Task { isWriting = true }
    }
}

private struct NoteRow: View {
    let note: Note
    let isSelected: Bool
    let select: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: Spacing.snug) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(note.title.isEmpty ? "New note" : note.title).font(.control).lineLimit(1)
                    Text(note.changedAt, format: .relative(presentation: .named)).font(.caption)
                        .foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                if note.isPinned {
                    Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.secondary)
                        .accessibilityLabel("Pinned")
                }
            }
            .padding(.horizontal, Spacing.small)
            .padding(.vertical, Spacing.tiny)
            .rowSurface(isSelected: isSelected, isHovered: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
