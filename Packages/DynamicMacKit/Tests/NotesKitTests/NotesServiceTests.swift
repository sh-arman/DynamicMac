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

    @Test func quittingRightAfterTypingLosesNothing() async throws {
        await notes.load()
        _ = add("Last words")
        notes.saveNow()
        #expect(try await store.notes().map(\.body) == ["Last words"])
        await notes.flush()
        #expect(!notes.hasProblem)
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

    @Test func foldersTagsAndSearchNarrowTheList() async throws {
        let list = add("# Shopping\nmilk #Home #home, see page #1 and a.com/#part")
        #expect(list.title == "Shopping" && list.tags == ["home"])
        let work = add("Call Ada #work")
        notes.move(work.id, to: " Office ")
        #expect(notes.folders == ["Office"] && notes.tags == ["home", "work"])
        notes.filter = .folder("Office")
        #expect(notes.found.map(\.id) == [work.id])
        // A new note goes into the folder on screen.
        notes.add()
        #expect(notes.selected?.folder == "Office")
        notes.finish()
        notes.filter = .tag("home")
        #expect(notes.found.map(\.id) == [list.id])
        notes.filter = .all
        notes.query = "ada call"
        #expect(notes.found.map(\.id) == [work.id])
        await notes.flush()
        #expect(try await store.notes().first { $0.id == work.id }?.folder == "Office")
        notes.filter = .folder("Office")
        notes.move(work.id, to: "")
        #expect(notes.filter == .all && notes.folders.isEmpty)
    }

    @Test func insertsCopiedTextButNothingPrivate() {
        #expect(!notes.insertCopy())
        pasteboard.setString("Copied", forType: .string)
        #expect(notes.insertCopy())
        #expect(notes.insertCopy())
        #expect(notes.notes.map(\.body) == ["Copied\nCopied"])
        #expect(notes.insertCopy(inNewNote: true) && notes.notes.count == 2)
        pasteboard.clearContents()
        pasteboard.setString("Secret", forType: .string)
        pasteboard.setString("", forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
        #expect(!notes.insertCopy())
    }

    @Test func readsTheCommonPartOfMarkdown() {
        let text =
            "# Plan\nFirst\nsecond\n\n- one\n  - two\n- [ ] open\n- [x] done\n1. step\n> said\n---\n```\n# code\n```\n#tag"
        #expect(
            MarkdownBlock.blocks(of: text) == [
                .heading(1, "Plan"), .text("First\nsecond"), .item(mark: "•", text: "one", level: 0),
                .item(mark: "•", text: "two", level: 1), .task(isDone: false, text: "open", line: 6),
                .task(isDone: true, text: "done", line: 7), .item(mark: "1.", text: "step", level: 0), .quote("said"),
                .rule, .code("# code"), .text("#tag"),
            ])
        #expect(MarkdownBlock.toggleTask(at: 1, in: "a\n- [ ] b") == "a\n- [x] b")
        #expect(MarkdownBlock.toggleTask(at: 9, in: "a") == "a")
    }
}
