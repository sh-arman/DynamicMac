import AppKit
import CoreKit
import Testing

@testable import NotesKit
@testable import PersistenceKit

final class NotesServiceTests {
    private let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let pasteboard = NSPasteboard.withUniqueName()
    private let store: NoteStore
    private let notes: NotesService

    init() throws {
        store = NoteStore(database: try AppDatabase.open(in: directory))
        notes = NotesService(
            store: store,
            settings: NotesSettings(defaults: try #require(UserDefaults(suiteName: "Notes.\(UUID().uuidString)"))),
            pasteboard: pasteboard)
    }

    isolated deinit {
        pasteboard.releaseGlobally()
        try? FileManager.default.removeItem(at: directory)
    }

    private func add(_ body: String) -> Note {
        notes.add()
        notes.write(body, in: notes.selectedID!)
        return notes.selected!
    }

    @Test func savesWhatIsWrittenAndNothingEmpty() async throws {
        await notes.load()
        _ = add("First\nline")
        notes.add()
        notes.add()
        #expect(notes.notes.count == 2)
        notes.finish()
        await notes.flush()
        #expect(notes.notes.count == 1)
        #expect(try await store.notes().map(\.body) == ["First\nline"])
    }

    @Test func deletingCanBeUndoneOnce() async throws {
        let (first, second) = (add("First"), add("Second"))
        notes.delete(second)
        await notes.flush()
        #expect(try await store.notes().map(\.id) == [first.id])
        #expect(notes.selected?.id == first.id)
        notes.restore()
        await notes.flush()
        #expect(try await store.notes().count == 2)
        #expect(notes.selected?.body == "Second")
        notes.delete(first)
        notes.finish()
        #expect(notes.deleted == nil)
    }

    @Test func pinnedNotesComeFirst() {
        let old = add("Old")
        _ = add("New")
        #expect(notes.sorted.map(\.body) == ["New", "Old"])
        notes.togglePin(old.id)
        #expect(notes.sorted.map(\.body) == ["Old", "New"])
        notes.togglePin(old.id)
        notes.write("Old, changed", in: old.id)
        #expect(notes.sorted.first?.id == old.id)
        notes.settings.order = .created
        #expect(notes.sorted.first?.body == "New")
    }

    @Test func erasingLeavesNothingBehind() async throws {
        _ = add("Secret")
        await notes.removeAll()
        await notes.flush()
        #expect(notes.notes.isEmpty)
        #expect(try await store.notes().isEmpty)
        let file = directory.appending(path: AppDatabase.fileName)
        #expect(try Data(contentsOf: file).range(of: Data("Secret".utf8)) == nil)
    }
}
