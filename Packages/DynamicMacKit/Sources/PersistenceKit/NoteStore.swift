import Foundation
import GRDB

public struct Note: Sendable, Identifiable, Hashable {
    public let id: UUID
    public var body: String
    public var isPinned: Bool
    public let createdAt: Date
    public var changedAt: Date

    public init(id: UUID = UUID(), body: String = "", isPinned: Bool = false, createdAt: Date = .now) {
        self.id = id
        self.body = body
        self.isPinned = isPinned
        self.createdAt = createdAt
        changedAt = createdAt
    }

    public var isEmpty: Bool { body.allSatisfy(\.isWhitespace) }
}

public struct NoteStore: Sendable {
    private let pool: DatabasePool

    public init(database: AppDatabase) {
        pool = database.pool
    }

    public func notes() async throws -> [Note] {
        try await pool.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM note").compactMap { row in
                guard let id = UUID(uuidString: row["id"]) else { return nil }
                var note = Note(
                    id: id, body: row["body"], isPinned: row["is_pinned"],
                    createdAt: Date(timeIntervalSince1970: row["created_at"]))
                note.changedAt = Date(timeIntervalSince1970: row["changed_at"])
                return note
            }
        }
    }

    /// An empty note is not worth keeping, so this removes it.
    public func save(_ note: Note) async throws {
        guard !note.isEmpty else { return try await remove(note.id) }
        try await pool.write { db in
            try db.execute(
                sql: """
                    INSERT INTO note (id, body, is_pinned, created_at, changed_at) VALUES (?, ?, ?, ?, ?)
                    ON CONFLICT (id) DO UPDATE
                    SET body = excluded.body, is_pinned = excluded.is_pinned, changed_at = excluded.changed_at
                    """,
                arguments: [
                    note.id.uuidString, note.body, note.isPinned, note.createdAt.timeIntervalSince1970,
                    note.changedAt.timeIntervalSince1970,
                ])
        }
    }

    public func remove(_ id: UUID) async throws {
        try await pool.write { try $0.execute(sql: "DELETE FROM note WHERE id = ?", arguments: [id.uuidString]) }
    }

    public func removeAll() async throws {
        try await pool.write { try $0.execute(sql: "DELETE FROM note") }
    }
}
