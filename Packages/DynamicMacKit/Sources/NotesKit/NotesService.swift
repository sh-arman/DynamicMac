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

nonisolated enum NoteFilter: Hashable {
    case all
    case folder(String)
    case tag(String)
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
    var query = ""
    /// Shows only the notes of one folder, or with one tag.
    var filter = NoteFilter.all
    /// Whether the note shows its Markdown as formatted text.
    var isReading = false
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

    /// The notes that fit the search and the filter.
    var found: [Note] {
        search(query).filter { note in
            switch filter {
            case .all: true
            case .folder(let name): note.folder == name
            case .tag(let tag): note.tags.contains(tag)
            }
        }
    }

    /// The notes with all of these words.
    public func search(_ text: String) -> [Note] {
        let words = text.split(whereSeparator: \.isWhitespace)
        return sorted.filter { note in words.allSatisfy { note.body.localizedStandardContains($0) } }
    }

    var folders: [String] { Self.names(notes.map(\.folder).filter { !$0.isEmpty }) }
    var tags: [String] { Self.names(notes.flatMap(\.tags)) }

    private static func names(_ names: [String]) -> [String] {
        Set(names).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    var selected: Note? { notes.first { $0.id == selectedID } ?? found.first }

    public func select(_ note: Note) {
        (query, filter) = ("", .all)
        selectedID = note.id
    }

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

    /// Starts a note in the folder on screen, or goes back to one that is still empty.
    public func add() {
        query = ""
        isReading = false
        var folder = ""
        if case .folder(let name) = filter { folder = name } else { filter = .all }
        if let empty = notes.first(where: \.isEmpty) {
            selectedID = empty.id
            move(empty.id, to: folder)
        } else {
            let note = Note(folder: folder)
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

    /// An empty name takes the note out of its folder.
    func move(_ id: UUID, to folder: String) {
        change(id) { $0.folder = String(folder.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40)) }
        if case .folder(let name) = filter, !folders.contains(name) { filter = .all }
    }

    /// The last copy, if it is text that may be kept. Password managers mark what must not be.
    private var copiedText: String? {
        let marks = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType"]
        guard pasteboard.availableType(from: marks.map { NSPasteboard.PasteboardType($0) }) == nil,
            let text = pasteboard.string(forType: .string), !text.allSatisfy(\.isWhitespace)
        else { return nil }
        return text
    }

    /// Puts the last copied text at the end of the note, or in a new one. `false` if there is none.
    @discardableResult public func insertCopy(inNewNote isNew: Bool = false) -> Bool {
        guard let text = copiedText else { return false }
        if isNew || selected == nil { add() }
        guard let note = selected else { return false }
        isReading = false
        write(note.isEmpty ? text : note.body + (note.body.hasSuffix("\n") ? "" : "\n") + text, in: note.id)
        return true
    }

    func togglePin(_ id: UUID) { change(id) { $0.isPinned.toggle() } }

    func delete(_ note: Note) {
        let list = found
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
        query = ""
    }

    public func removeAll() async {
        saving?.cancel()
        unsaved = [:]
        do {
            try await store.removeAll()
            (notes, deleted, selectedID, filter) = ([], nil, nil, .all)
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

    /// A note counts as unsaved until it is written, so quitting in between loses nothing.
    func flush() async {
        saving = nil
        for id in unsaved.keys {
            guard let note = unsaved[id] else { continue }
            do {
                try await store.save(note)
                if unsaved[id] == note { unsaved[id] = nil }
                hasProblem = false
            } catch {
                failed(error)
            }
        }
    }

    /// Writes at once and waits for it. Only for the moment the app quits.
    public func saveNow() {
        saving?.cancel()
        do { try store.saveNow(unsaved.values) } catch { failed(error) }
        unsaved = [:]
    }

    private func failed(_ error: any Error) {
        hasProblem = true
        Log.persistence.error("Notes: \(String(describing: error), privacy: .private)")
    }
}
