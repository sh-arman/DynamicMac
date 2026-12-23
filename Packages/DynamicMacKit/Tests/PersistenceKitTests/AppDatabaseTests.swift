import Foundation
import GRDB
import Testing

@testable import PersistenceKit

struct AppDatabaseTests {
    private let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private var backupPath: String {
        directory.appending(path: AppDatabase.backupFileName).path(percentEncoded: false)
    }

    private func insertClip(_ db: Database, body: String, hash: String = UUID().uuidString) throws {
        try db.execute(
            sql: """
                INSERT INTO clip (uuid, kind, origin, content_hash, title, body_text, first_copied_at, last_copied_at)
                VALUES (?, 'text', 'clipboard', ?, 'Title', ?, 1, 1)
                """,
            arguments: [UUID().uuidString, hash, body])
    }

    private func matches(_ db: Database, _ text: String) throws -> Int {
        try Int.fetchOne(db, sql: "SELECT count(*) FROM clip_fts WHERE clip_fts MATCH ?", arguments: ["\"\(text)\""])!
    }

    @Test func dataSurvivesReopeningWithoutABackup() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try AppDatabase.open(in: directory).pool.write { try insertClip($0, body: "hello") }
        let count = try AppDatabase.open(in: directory).pool.read {
            try Int.fetchOne($0, sql: "SELECT count(*) FROM clip")
        }
        #expect(count == 1)
        #expect(!FileManager.default.fileExists(atPath: backupPath))
    }

    @Test func dataFolderIsPrivateToTheUser() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        _ = try AppDatabase.open(in: directory)
        let attributes = try FileManager.default.attributesOfItem(atPath: directory.path(percentEncoded: false))
        #expect(attributes[.posixPermissions] as? Int == 0o700)
    }

    @Test func searchFollowsInsertUpdateAndDelete() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try AppDatabase.open(in: directory).pool.write { db in
            try insertClip(db, body: "quarterly invoice")
            #expect(try matches(db, "nvoic") == 1)
            try db.execute(sql: "UPDATE clip SET body_text = 'receipt', ocr_text = 'total due'")
            #expect(try matches(db, "nvoic") == 0)
            #expect(try matches(db, "otal d") == 1)
            try db.execute(sql: "DELETE FROM clip")
            #expect(try matches(db, "receipt") == 0)
            try db.execute(sql: "INSERT INTO clip_fts(clip_fts) VALUES ('integrity-check')")
            #expect(try String.fetchOne(db, sql: "PRAGMA integrity_check") == "ok")
        }
    }

    @Test func rejectsDuplicateContentAndUnknownReferences() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        let pool = try AppDatabase.open(in: directory).pool
        try pool.write { try insertClip($0, body: "a", hash: "same") }
        #expect(throws: DatabaseError.self) {
            try pool.write { try insertClip($0, body: "b", hash: "same") }
        }
        #expect(throws: DatabaseError.self) {
            try pool.write { try $0.execute(sql: "UPDATE clip SET source_bundle_id = 'missing.app'") }
        }
    }

    @Test func backsUpExistingDataBeforeANewMigration() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try AppDatabase.open(in: directory).pool.write { try insertClip($0, body: "keep me") }
        var next = Schema.migrator
        next.registerMigration("v2-test") { try $0.execute(sql: "DELETE FROM clip") }

        let migrated = try AppDatabase.open(in: directory, migrator: next)

        #expect(try migrated.pool.read { try Int.fetchOne($0, sql: "SELECT count(*) FROM clip") } == 0)
        let backup = try DatabaseQueue(path: backupPath)
        #expect(try backup.read { try String.fetchOne($0, sql: "SELECT body_text FROM clip") } == "keep me")
    }

    @Test func failedMigrationLeavesDataUnchanged() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try AppDatabase.open(in: directory).pool.write { try insertClip($0, body: "keep me") }
        var broken = Schema.migrator
        broken.registerMigration("v2-broken") { try $0.execute(sql: "DELETE FROM clip; SELECT * FROM missing") }

        #expect(throws: StorageError.self) { try AppDatabase.open(in: directory, migrator: broken) }

        let count = try AppDatabase.open(in: directory).pool.read {
            try Int.fetchOne($0, sql: "SELECT count(*) FROM clip")
        }
        #expect(count == 1)
    }

    @Test func refusesADatabaseFromANewerVersion() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        var newer = Schema.migrator
        newer.registerMigration("v99-future") { _ in }
        _ = try AppDatabase.open(in: directory, migrator: newer)
        #expect(throws: StorageError.newerSchema) { try AppDatabase.open(in: directory) }
    }

    @Test func notesFromBeforeFoldersStay() async throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let old = try DatabasePool(path: directory.appending(path: AppDatabase.fileName).path(percentEncoded: false))
        try Schema.migrator.migrate(old, upTo: "v3-notes")
        let id = UUID()
        try await old.write {
            try $0.execute(
                sql: "INSERT INTO note (id, body, is_pinned, created_at, changed_at) VALUES (?, 'Sample', 1, 1, 2)",
                arguments: [id.uuidString])
        }
        try old.close()
        let store = NoteStore(database: try AppDatabase.open(in: directory))
        let note = try #require(try await store.notes().first)
        #expect(note.id == id && note.body == "Sample" && note.isPinned && note.folder.isEmpty)
    }
}
