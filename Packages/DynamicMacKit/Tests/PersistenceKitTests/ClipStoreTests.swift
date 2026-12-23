import Foundation
import GRDB
import Testing

@testable import PersistenceKit

struct ClipStoreTests {
    private let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let database: AppDatabase
    private let store: ClipStore

    init() throws {
        database = try AppDatabase.open(in: directory)
        store = try ClipStore(database: database)
    }

    private func clip(_ text: String, kind: ClipKind = .text, data: Data? = nil, app: String? = nil) -> NewClip {
        NewClip(
            kind: kind, contentHash: text, title: text, text: text,
            source: app.map { SourceApp(bundleID: $0, name: $0) },
            representations: [
                ClipRepresentation(itemIndex: 0, type: "public.utf8-plain-text", data: data ?? Data(text.utf8))
            ])
    }

    private var blobFiles: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: directory.appending(path: "Blobs").path())) ?? []
    }

    @Test func savesAndReadsBackSmallAndLargeContent() async throws {
        let large = Data(repeating: 7, count: 300_000)
        let small = try await store.save(clip("small"))
        let big = try await store.save(clip("big", data: large))
        #expect(try await store.representations(of: small.id).first?.data == Data("small".utf8))
        #expect(try await store.representations(of: big.id).first?.data == large)
        #expect(blobFiles.count == 1)
    }

    @Test func copyingTheSameContentAgainMovesItToTheTop() async throws {
        let first = try await store.save(clip("one"), at: Date(timeIntervalSince1970: 1))
        _ = try await store.save(clip("two"), at: Date(timeIntervalSince1970: 2))
        let again = try await store.save(clip("one"), at: Date(timeIntervalSince1970: 3))
        #expect(again.id == first.id)
        #expect(again.copyCount == 2)
        #expect(try await store.clips(ClipQuery()).map(\.title) == ["one", "two"])
    }

    @Test(arguments: ["needle", "NEEDLE", "eedl", "ne", "\"", "100%", "a_b", "' OR 1=1 --"])
    func searchFindsLiteralTextOnly(_ text: String) async throws {
        _ = try await store.save(clip("a needle in \" hay 100% a_b ' OR 1=1 -- end"))
        _ = try await store.save(clip("something else"))
        var query = ClipQuery()
        query.text = text
        #expect(try await store.clips(query).count == 1)
    }

    @Test func filtersByScopeAndApp() async throws {
        let link = try await store.save(clip("https://example.com", kind: .url, app: "app.one"))
        let note = try await store.save(clip("note", app: "app.two"))
        try await store.setFavorite(true, note.id)
        try await store.setPinned(true, link.id)
        let category = try #require(try await store.addCategory("Work"))
        try await store.setCategory(category.id, isMember: true, clip: note.id)

        func ids(_ scope: ClipQuery.Scope, app: String? = nil) async throws -> [Int64] {
            var query = ClipQuery()
            query.scope = scope
            query.sourceBundleID = app
            return try await store.clips(query).map(\.id)
        }
        #expect(try await ids(.kind(.url)) == [link.id])
        #expect(try await ids(.pinned) == [link.id])
        #expect(try await ids(.favorites) == [note.id])
        #expect(try await ids(.category(category.id)) == [note.id])
        #expect(try await ids(.all, app: "app.two") == [note.id])
        // Pinned clips come first, whatever their age.
        #expect(try await ids(.all) == [link.id, note.id])
    }

    @Test func recognizedTextBecomesSearchable() async throws {
        let image = try await store.save(clip("picture", kind: .image))
        #expect(try await store.pendingRecognition() == [image.id])
        try await store.setRecognizedText("invoice total", image.id)
        var query = ClipQuery()
        query.text = "invoice"
        #expect(try await store.clips(query).map(\.id) == [image.id])
        #expect(try await store.pendingRecognition().isEmpty)
    }

    @Test func cleanupKeepsWhatTheUserMarked() async throws {
        let old = Date(timeIntervalSince1970: 0)
        let plain = try await store.save(clip("plain"), at: old)
        let pinned = try await store.save(clip("pinned"), at: old)
        let favorite = try await store.save(clip("favorite"), at: old)
        try await store.setPinned(true, pinned.id)
        try await store.setFavorite(true, favorite.id)
        try await store.removeExpired(olderThan: .now, maxBytes: nil)
        let left = Set(try await store.clips(ClipQuery()).map(\.id))
        #expect(left == [pinned.id, favorite.id])
        #expect(!left.contains(plain.id))
    }

    @Test func sizeLimitRemovesTheOldestFirst() async throws {
        var ids: [Int64] = []
        for index in 0..<5 {
            let data = Data(repeating: UInt8(index), count: 100_000)
            let saved = try await store.save(
                clip("\(index)", data: data), at: Date(timeIntervalSince1970: Double(index + 1)))
            ids.append(saved.id)
        }
        // A pinned clip stays and leaves the whole limit to the others.
        try await store.setPinned(true, ids[0])
        #expect(try await store.expired(olderThan: nil, maxBytes: 500_000).isEmpty)
        #expect(try await store.expired(olderThan: nil, maxBytes: 250_000).sorted() == [ids[1], ids[2]])
        #expect(try await store.expired(olderThan: Date(timeIntervalSince1970: 2.5), maxBytes: nil) == [ids[1]])
        try await store.removeExpired(olderThan: nil, maxBytes: 250_000)
        #expect(Set(try await store.clips(ClipQuery()).map(\.id)) == [ids[0], ids[3], ids[4]])
        #expect(blobFiles.count == 3)
    }

    @Test func sharedContentSurvivesUntilItsLastClipIsDeleted() async throws {
        let data = Data(repeating: 1, count: 100_000)
        let first = try await store.save(clip("one", data: data))
        let second = try await store.save(clip("two", data: data))
        try await store.delete(first.id)
        #expect(try await store.representations(of: second.id).first?.data == data)
        try await store.delete(second.id)
        #expect(blobFiles.isEmpty)
    }

    @Test func searchStaysFastWithTenThousandClips() async throws {
        for index in 0..<10_000 {
            _ = try await store.save(clip("clip number \(index) about \(index % 7 == 0 ? "budget" : "nothing") today"))
        }
        var query = ClipQuery()
        query.limit = 300
        var slowest = Duration.zero
        for text in ["budget", "numb", "9", "ab", ""] {
            query.text = text
            let start = ContinuousClock.now
            #expect(try await store.clips(query).count == 300)
            slowest = max(slowest, start.duration(to: .now))
        }
        print("Slowest search over 10,000 clips: \(slowest)")
        #expect(slowest < .milliseconds(200))
    }

    @Test func erasingLeavesNoTraceOnDisk() async throws {
        let secret = "correct-horse-battery-staple"
        _ = try await store.save(clip(secret, app: "app.one"))
        _ = try await store.save(clip("large", data: Data(String(repeating: secret, count: 5000).utf8)))
        try await store.eraseAll()
        #expect(try await store.usage() == (0, 0))
        let files = try FileManager.default.subpathsOfDirectory(atPath: directory.path())
        #expect(!files.isEmpty)
        for file in files {
            guard let data = try? Data(contentsOf: directory.appending(path: file)) else { continue }
            #expect(data.range(of: Data(secret.utf8)) == nil, "\(file)")
        }
    }

    @Test func deletingOneClipOrNoteLeavesNoTraceOnDisk() async throws {
        let secret = "correct-horse-battery-staple"
        let deleted = try await store.save(clip(secret, app: "app.one"))
        _ = try await store.save(clip("kept"))
        let notes = NoteStore(database: database)
        let note = Note(body: secret)
        try await notes.save(note)
        try Data(secret.utf8).write(to: directory.appending(path: AppDatabase.backupFileName))
        try await store.delete(deleted.id)
        try await notes.remove(note.id)
        for file in try FileManager.default.subpathsOfDirectory(atPath: directory.path()) {
            guard let data = try? Data(contentsOf: directory.appending(path: file)) else { continue }
            #expect(data.range(of: Data(secret.utf8)) == nil, "\(file)")
        }
        #expect(try await store.usage().clips == 1)
    }

    @Test func editingANoteLeavesNoTraceOnDisk() async throws {
        let secret = "correct-horse-battery-staple"
        let notes = NoteStore(database: database)
        var note = Note(body: secret)
        try await notes.save(note)
        note.body = "harmless"
        try await notes.save(note)
        for file in try FileManager.default.subpathsOfDirectory(atPath: directory.path()) {
            guard let data = try? Data(contentsOf: directory.appending(path: file)) else { continue }
            #expect(data.range(of: Data(secret.utf8)) == nil, "\(file)")
        }
    }

    @Test func removesFilesLeftByACrash() async throws {
        let kept = try await store.save(clip("kept", data: Data(repeating: 2, count: 100_000)))
        try Data("orphan".utf8).write(to: directory.appending(path: "Blobs/orphan"))
        try await store.removeUnusedFiles()
        #expect(blobFiles.count == 1)
        #expect(try await store.representations(of: kept.id).first?.data.count == 100_000)
    }

    @Test func dataIsPrivateToTheUser() async throws {
        _ = try await store.save(clip("large", data: Data(repeating: 3, count: 100_000)))
        func permissions(_ path: String) throws -> Int? {
            try FileManager.default.attributesOfItem(atPath: directory.appending(path: path).path())[.posixPermissions]
                as? Int
        }
        #expect(try permissions("") == 0o700)
        #expect(try permissions("Blobs") == 0o700)
        #expect(try permissions("Blobs/\(try #require(blobFiles.first))") == 0o600)
    }

    @Test func trayKeepsUserFilesAndDeletesItsOwn() async throws {
        let tray = try TrayStore(database: database)
        let userFile = directory.appending(path: "user.txt")
        try Data("mine".utf8).write(to: userFile)
        try await tray.add(name: "user.txt", type: "public.text", location: .bookmark(try userFile.bookmarkData()))
        let folder = try tray.makeFolder()
        try Data("owned".utf8).write(to: folder.appending(path: "a.txt"))
        try await tray.add(
            name: "a.txt", type: "public.text", location: .owned("\(folder.lastPathComponent)/a.txt"))
        _ = try tray.makeFolder()
        try await tray.removeUnusedFiles()
        #expect(
            try FileManager.default.contentsOfDirectory(atPath: tray.directory.path()) == [folder.lastPathComponent])

        for item in try await tray.items() { try await tray.remove(item) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: tray.directory.path()).isEmpty)
        #expect(FileManager.default.fileExists(atPath: userFile.path()))
    }
}
