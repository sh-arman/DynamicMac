import AppKit
import CoreKit
import Observation
import PersistenceKit

public typealias NotesSettings = PreferenceStore<NotesPreferences>

public nonisolated enum NoteOrder: String, Codable, CaseIterable, Identifiable, Sendable {
    case changed = "Last changed"
    case created = "Last added"

    public var id: Self { self }
}

public nonisolated enum NoteSize: String, Codable, CaseIterable, Identifiable, Sendable {
    case small = "Small"
    case medium = "Medium"
    case large = "Large"

    public var id: Self { self }

    var points: CGFloat {
        switch self {
        case .small: 12
        case .medium: 14
        case .large: 17
        }
    }
}

public nonisolated struct NotesPreferences: Preferences {
    public var order = NoteOrder.changed
    public var size = NoteSize.medium

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case order = "notesOrder"
        case size = "notesSize"
    }
}

/// The user's notes. Every change is saved on its own.
@Observable
public final class NotesService {
    public let settings: NotesSettings
    public private(set) var notes: [Note] = []
    public private(set) var hasProblem = false
    var selectedID: UUID?
    /// The last deleted note, until the island closes.
    private(set) var deleted: Note?
    @ObservationIgnored private let store: NoteStore
    @ObservationIgnored private let pasteboard: NSPasteboard
    @ObservationIgnored private var unsaved: [UUID: Note] = [:]
    @ObservationIgnored private var saving: Task<Void, Never>?
    @ObservationIgnored private var isLoaded = false

    public init(store: NoteStore, settings: NotesSettings, pasteboard: NSPasteboard) {
        self.store = store
        self.settings = settings
        self.pasteboard = pasteboard
    }

    /// Pinned notes first.
    public var sorted: [Note] {
        let key: (Note) -> Date = settings.order == .changed ? \.changedAt : \.createdAt
        return notes.sorted { $0.isPinned != $1.isPinned ? $0.isPinned : key($0) > key($1) }
    }

    var selected: Note? { notes.first { $0.id == selectedID } ?? sorted.first }

    public func load() async {
        guard !isLoaded else { return }
        do {
            let saved = try await store.notes()
            // A note may have been started in the meantime.
            guard !isLoaded else { return }
            isLoaded = true
            notes += saved
        } catch {
            failed(error)
        }
    }

    /// Starts a note, or goes back to one that is still empty.
    public func add() {
        if let empty = notes.first(where: \.isEmpty) {
            selectedID = empty.id
        } else {
            let note = Note()
            notes.append(note)
            selectedID = note.id
        }
    }

    func write(_ body: String, in id: UUID) {
        change(id) { note in
            note.body = body
            note.changedAt = .now
        }
    }

    func togglePin(_ id: UUID) { change(id) { $0.isPinned.toggle() } }

    func delete(_ note: Note) {
        let list = sorted
        // The neighbor takes its place.
        if let index = list.firstIndex(where: { $0.id == note.id }) {
            selectedID = (list.dropFirst(index + 1).first ?? list.prefix(index).last)?.id
        }
        notes.removeAll { $0.id == note.id }
        if !note.isEmpty { deleted = note }
        var empty = note
        empty.body = ""
        save(empty)
    }

    func restore() {
        guard let note = deleted else { return }
        deleted = nil
        notes.append(note)
        selectedID = note.id
        save(note)
    }

    func copy(_ note: Note) {
        pasteboard.clearContents()
        pasteboard.setString(note.body, forType: .string)
    }

    /// Forgets notes without text and what could be undone.
    func finish() {
        notes.removeAll(where: \.isEmpty)
        deleted = nil
    }

    public func removeAll() async {
        saving?.cancel()
        unsaved = [:]
        do {
            try await store.removeAll()
            (notes, deleted, selectedID) = ([], nil, nil)
        } catch {
            failed(error)
        }
    }

    private func change(_ id: UUID, _ edit: (inout Note) -> Void) {
        guard let index = notes.firstIndex(where: { $0.id == id }) else { return }
        var note = notes[index]
        edit(&note)
        guard note != notes[index] else { return }
        notes[index] = note
        save(note)
    }

    /// Waits a moment, so that a word does not become ten writes.
    private func save(_ note: Note) {
        unsaved[note.id] = note
        guard saving == nil else { return }
        saving = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            await self?.flush()
        }
    }

    func flush() async {
        saving = nil
        let changes = unsaved
        unsaved = [:]
        for note in changes.values {
            do {
                try await store.save(note)
                hasProblem = false
            } catch {
                if unsaved[note.id] == nil { unsaved[note.id] = note }
                failed(error)
            }
        }
    }

    private func failed(_ error: any Error) {
        hasProblem = true
        Log.persistence.error("Notes: \(String(describing: error), privacy: .private)")
    }
}
