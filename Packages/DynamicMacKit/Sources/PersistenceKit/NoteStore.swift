import Foundation
import GRDB

public struct Note: Sendable, Identifiable, Hashable {
    public let id: UUID
    public var body: String
    public var isPinned: Bool
    /// Empty without a folder. A folder exists as long as a note is in it.
    public var folder: String
    public let createdAt: Date
    public var changedAt: Date

    public init(
        id: UUID = UUID(), body: String = "", isPinned: Bool = false, folder: String = "", createdAt: Date = .now
    ) {
        self.id = id
        self.body = body
        self.isPinned = isPinned
        self.folder = folder
        self.createdAt = createdAt
        changedAt = createdAt
    }

    public var isEmpty: Bool { body.allSatisfy(\.isWhitespace) }

    /// The first line with text.
    public var title: String {
        body.split(whereSeparator: \.isNewline).first { !$0.allSatisfy(\.isWhitespace) }
            .map { String($0.drop { $0 == "#" || $0.isWhitespace }.prefix(80)) } ?? ""
    }

    /// Every "#word" in the text, once and in small letters. A heading has a space after its sign, and a tag needs a
    /// letter, so "#1" and links with a "#" are none.
    public var tags: [String] {
        var tags: [String] = []
        for word in body.split(whereSeparator: \.isWhitespace) where word.first == "#" {
            let tag = word.dropFirst().prefix { $0.isLetter || $0.isNumber || "-_/".contains($0) }.lowercased()
            if tag.contains(where: \.isLetter), !tags.contains(tag) { tags.append(tag) }
        }
        return tags
    }
}

public struct NoteStore: Sendable {
    private let pool: DatabasePool
    private let database: AppDatabase

    public init(database: AppDatabase) {
        pool = database.pool
        self.database = database
    }

    public func notes() async throws -> [Note] {
        try await pool.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM note").compactMap { row in
                guard let id = UUID(uuidString: row["id"]) else { return nil }
                var note = Note(
                    id: id, body: row["body"], isPinned: row["is_pinned"], folder: row["folder"],
                    createdAt: Date(timeIntervalSince1970: row["created_at"]))
                note.changedAt = Date(timeIntervalSince1970: row["changed_at"])
                return note
            }
        }
    }

    /// An empty note is not worth keeping, so this removes it.
    @concurrent public func save(_ note: Note) async throws {
        guard !note.isEmpty else { return try await remove(note.id) }
        try await pool.write { try Self.save(note, in: $0) }
        // The text from before an edit would stay readable in the log.
        database.foldLog()
    }

    /// The same without waiting for a turn, for the moment the app quits.
    public func saveNow(_ notes: some Collection<Note>) throws {
        guard !notes.isEmpty else { return }
        try pool.write { db in
            for note in notes {
                if note.isEmpty {
                    try db.execute(sql: "DELETE FROM note WHERE id = ?", arguments: [note.id.uuidString])
                } else {
                    try Self.save(note, in: db)
                }
            }
        }
        database.foldLog()
    }

    private static func save(_ note: Note, in db: Database) throws {
        try db.execute(
            sql: """
                INSERT INTO note (id, body, is_pinned, folder, created_at, changed_at) VALUES (?, ?, ?, ?, ?, ?)
                ON CONFLICT (id) DO UPDATE
                SET body = excluded.body, is_pinned = excluded.is_pinned, folder = excluded.folder,
                    changed_at = excluded.changed_at
                """,
            arguments: [
                note.id.uuidString, note.body, note.isPinned, note.folder, note.createdAt.timeIntervalSince1970,
                note.changedAt.timeIntervalSince1970,
            ])
    }

    public func remove(_ id: UUID) async throws {
        try await delete("id = ?", [id.uuidString])
    }

    public func removeAll() async throws {
        try await delete("1", [])
    }

    @concurrent private func delete(_ condition: String, _ arguments: StatementArguments) async throws {
        try await pool.write { try $0.execute(sql: "DELETE FROM note WHERE \(condition)", arguments: arguments) }
        database.removeTraces()
    }
}
