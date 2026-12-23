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

private struct NotesView: View {
    let service: NotesService
    @Environment(\.takeKeyboard) private var takeKeyboard
    @FocusState private var isWriting: Bool

    var body: some View {
        HStack(spacing: Spacing.small) {
            VStack(alignment: .leading, spacing: Spacing.snug) {
                HStack(spacing: 0) {
                    Text("Notes").font(.cardTitle).padding(.leading, Spacing.small)
                    Spacer(minLength: 0)
                    IconButton("New Note", symbol: "square.and.pencil", action: add)
                }
                ScrollView {
                    LazyVStack(spacing: Spacing.hair) {
                        ForEach(service.sorted) { note in
                            NoteRow(note: note, isSelected: note.id == service.selected?.id) {
                                service.selectedID = note.id
                            }
                        }
                    }
                }
                .scrollIndicators(.never)
            }
            .padding(Spacing.small)
            .frame(width: 210)
            .cardSurface(radius: Radius.widget)
            Group {
                if let note = service.selected {
                    editor(note)
                } else {
                    VStack(spacing: 0) {
                        EmptyMessage(
                            "No notes yet", detail: "Write down what you want to remember. Notes stay on this Mac.",
                            symbol: "note.text")
                        Button("New Note", action: add).quietButton()
                        undo.padding(.top, Spacing.small)
                    }
                    .padding(.bottom, Spacing.large)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .cardSurface(radius: Radius.widget)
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
                IconButton(note.isPinned ? "Unpin Note" : "Pin Note", symbol: note.isPinned ? "pin.fill" : "pin") {
                    service.togglePin(note.id)
                }
                IconButton("Copy Note", symbol: "doc.on.doc") { service.copy(note) }
                    .disabled(note.isEmpty)
                IconButton("Delete Note", symbol: "trash") { service.delete(note) }
            }
            .frame(height: 24)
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
        .padding(Spacing.medium)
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

    private var title: String {
        note.body.split(whereSeparator: \.isNewline).first { !$0.allSatisfy(\.isWhitespace) }
            .map { String($0.prefix(80)) } ?? "New note"
    }

    var body: some View {
        Button(action: select) {
            HStack(spacing: Spacing.snug) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).font(.control).lineLimit(1)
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
