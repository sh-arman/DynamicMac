import Foundation
import GRDB

/// The only writer of clipboard history. Calls run one at a time, off the main thread.
public actor ClipStore {
    private let pool: DatabasePool
    private let blobs: BlobStore
    private let backupURL: URL

    public init(database: AppDatabase) throws {
        pool = database.pool
        backupURL = database.backupURL
        blobs = try BlobStore(directory: database.directory.appending(path: "Blobs"))
        // Rewrites the search index on delete, so removed text does not linger there. SQLite before 3.42 lacks it.
        try? pool.write { try $0.execute(sql: "INSERT INTO clip_fts(clip_fts, rank) VALUES ('secure-delete', 1)") }
    }

    /// Saves a copy, or moves the matching clip to the top when the content is already known.
    public func save(_ new: NewClip, at date: Date = .now) throws -> Clip {
        let now = date.timeIntervalSince1970
        let known = try pool.read { db in
            try Int64.fetchOne(db, sql: "SELECT id FROM clip WHERE content_hash = ?", arguments: [new.contentHash])
        }
        if let known {
            return try pool.write { db in
                try upsert(new.source, in: db)
                try db.execute(
                    sql: """
                        UPDATE clip SET last_copied_at = ?, copy_count = copy_count + 1,
                            source_bundle_id = coalesce(?, source_bundle_id) WHERE id = ?
                        """,
                    arguments: [now, new.source?.bundleID, known])
                return try fetch(known, in: db)
            }
        }
        let thumbnail = try new.thumbnail.map(blobs.prepare)
        let entries = try new.representations.map { ($0, try blobs.prepare($0.data)) }
        return try pool.write { db in
            try upsert(new.source, in: db)
            for entry in entries.map(\.1) + [thumbnail].compactMap(\.self) {
                try blobs.insert(entry, at: date, in: db)
            }
            try db.execute(
                sql: """
                    INSERT INTO clip (uuid, kind, origin, content_hash, title, body_text, ocr_state,
                        source_bundle_id, thumbnail_sha256, first_copied_at, last_copied_at)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """,
                arguments: [
                    UUID().uuidString, new.kind.rawValue, new.origin.rawValue, new.contentHash, new.title, new.text,
                    new.kind == .image ? "pending" : "none", new.source?.bundleID, thumbnail?.hash, now, now,
                ])
            let id = db.lastInsertedRowID
            for (representation, entry) in entries {
                try db.execute(
                    sql: """
                        INSERT INTO clip_representation (clip_id, item_index, uti, blob_sha256) VALUES (?, ?, ?, ?)
                        ON CONFLICT DO NOTHING
                        """,
                    arguments: [id, representation.itemIndex, representation.type, entry.hash])
            }
            return try fetch(id, in: db)
        }
    }

    /// Moves a clip to the top after it is copied from history.
    public func touch(_ id: Int64, at date: Date = .now) throws {
        try pool.write {
            try $0.execute(
                sql: "UPDATE clip SET last_copied_at = ? WHERE id = ?", arguments: [date.timeIntervalSince1970, id])
        }
    }

    // MARK: Reading

    public func clips(_ query: ClipQuery) throws -> [Clip] {
        var conditions: [String] = []
        var arguments: StatementArguments = []
        let text = query.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.count >= 3 {
            conditions.append("clip.id IN (SELECT rowid FROM clip_fts WHERE clip_fts MATCH ?)")
            arguments += ["\"\(text.replacing("\"", with: "\"\""))\""]
        } else if !text.isEmpty {
            // The trigram index needs three characters.
            let pattern = text.replacing("\\", with: "\\\\").replacing("%", with: "\\%").replacing("_", with: "\\_")
            conditions.append(
                "(title LIKE ? ESCAPE '\\' OR body_text LIKE ? ESCAPE '\\' OR ocr_text LIKE ? ESCAPE '\\')")
            arguments += ["%\(pattern)%", "%\(pattern)%", "%\(pattern)%"]
        }
        switch query.scope {
        case .all: break
        case .pinned: conditions.append("pin_order IS NOT NULL")
        case .favorites: conditions.append("is_favorite = 1")
        case .screenshots: conditions.append("origin = 'screenshot'")
        case .kind(let kind):
            conditions.append("kind = ?")
            arguments += [kind.rawValue]
        case .category(let id):
            conditions.append("clip.id IN (SELECT clip_id FROM clip_category WHERE category_id = ?)")
            arguments += [id]
        }
        if let bundleID = query.sourceBundleID {
            conditions.append("source_bundle_id = ?")
            arguments += [bundleID]
        }
        let filter = conditions.isEmpty ? "" : "WHERE " + conditions.joined(separator: " AND ")
        arguments += [query.limit]
        let sql =
            "\(Self.selectClip) \(filter) ORDER BY pin_order IS NULL, pin_order, last_copied_at DESC, id DESC LIMIT ?"
        return try pool.read { db in
            try Row.fetchAll(db, sql: sql, arguments: arguments).map(Self.clip)
        }
    }

    public func clip(_ id: Int64) throws -> Clip {
        try pool.read { try fetch(id, in: $0) }
    }

    public func representations(of id: Int64) throws -> [ClipRepresentation] {
        try pool.read { db in
            try Row.fetchAll(
                db, sql: "SELECT * FROM clip_representation WHERE clip_id = ? ORDER BY item_index", arguments: [id]
            ).compactMap { row in
                try blobs.data(row["blob_sha256"], in: db).map {
                    ClipRepresentation(itemIndex: row["item_index"], type: row["uti"], data: $0)
                }
            }
        }
    }

    public func data(for hash: String) throws -> Data? {
        try pool.read { try blobs.data(hash, in: $0) }
    }

    public func sources() throws -> [SourceApp] {
        try pool.read { db in
            try Row.fetchAll(
                db,
                sql: """
                    SELECT bundle_id, name FROM source_app
                    WHERE bundle_id IN (SELECT source_bundle_id FROM clip) ORDER BY name COLLATE NOCASE
                    """
            ).map { SourceApp(bundleID: $0["bundle_id"], name: $0["name"]) }
        }
    }

    /// Clip count and total size of stored content.
    public func usage() throws -> (clips: Int, bytes: Int) {
        try pool.read { db in
            (
                try Int.fetchOne(db, sql: "SELECT count(*) FROM clip") ?? 0,
                try Int.fetchOne(db, sql: "SELECT coalesce(sum(byte_count), 0) FROM blob") ?? 0
            )
        }
    }

    // MARK: Organizing

    public func setPinned(_ isPinned: Bool, _ id: Int64) throws {
        try pool.write {
            try $0.execute(
                sql: isPinned
                    ? "UPDATE clip SET pin_order = (SELECT coalesce(max(pin_order), 0) + 1 FROM clip) WHERE id = ?"
                    : "UPDATE clip SET pin_order = NULL WHERE id = ?",
                arguments: [id])
        }
    }

    public func setFavorite(_ isFavorite: Bool, _ id: Int64) throws {
        try pool.write {
            try $0.execute(sql: "UPDATE clip SET is_favorite = ? WHERE id = ?", arguments: [isFavorite, id])
        }
    }

    public func setKind(_ kind: ClipKind, _ id: Int64) throws {
        try pool.write { try $0.execute(sql: "UPDATE clip SET kind = ? WHERE id = ?", arguments: [kind.rawValue, id]) }
    }

    public func categories() throws -> [ClipCategory] {
        try pool.read {
            try Row.fetchAll($0, sql: "SELECT id, name FROM category ORDER BY sort_order")
                .map { ClipCategory(id: $0["id"], name: $0["name"]) }
        }
    }

    /// Returns the existing category when the name is taken.
    public func addCategory(_ name: String) throws -> ClipCategory? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        return try pool.write { db in
            try db.execute(
                sql: """
                    INSERT INTO category (name, symbol, sort_order)
                    VALUES (?, 'folder', (SELECT coalesce(max(sort_order), 0) + 1 FROM category)) ON CONFLICT DO NOTHING
                    """, arguments: [name])
            return try Row.fetchOne(db, sql: "SELECT id, name FROM category WHERE name = ?", arguments: [name])
                .map { ClipCategory(id: $0["id"], name: $0["name"]) }
        }
    }

    public func deleteCategory(_ id: Int64) throws {
        try pool.write { try $0.execute(sql: "DELETE FROM category WHERE id = ?", arguments: [id]) }
    }

    public func categoryIDs(of id: Int64) throws -> Set<Int64> {
        try pool.read {
            try Int64.fetchSet($0, sql: "SELECT category_id FROM clip_category WHERE clip_id = ?", arguments: [id])
        }
    }

    public func setCategory(_ categoryID: Int64, isMember: Bool, clip id: Int64) throws {
        try pool.write {
            try $0.execute(
                sql: isMember
                    ? "INSERT INTO clip_category (clip_id, category_id) VALUES (?, ?) ON CONFLICT DO NOTHING"
                    : "DELETE FROM clip_category WHERE clip_id = ? AND category_id = ?",
                arguments: [id, categoryID])
        }
    }

    // MARK: Text recognition

    public func pendingRecognition() throws -> [Int64] {
        try pool.read {
            try Int64.fetchAll($0, sql: "SELECT id FROM clip WHERE ocr_state = 'pending' ORDER BY last_copied_at DESC")
        }
    }

    /// Pass `nil` when recognition failed.
    public func setRecognizedText(_ text: String?, _ id: Int64) throws {
        try pool.write {
            try $0.execute(
                sql: "UPDATE clip SET ocr_text = ?, ocr_state = ? WHERE id = ?",
                arguments: [text ?? "", text == nil ? "failed" : "done", id])
        }
    }

    // MARK: Deleting

    public func delete(_ id: Int64) throws {
        try remove("id = ?", [id])
    }

    /// The clips that go when the history is limited to an age, a size or both.
    /// Pinned, favorite and categorized clips never go and do not count.
    public func expired(olderThan date: Date?, maxBytes: Int?) throws -> [Int64] {
        // Runs after every copy, so the usual case only adds up the sizes.
        if date == nil, try usage().bytes <= maxBytes ?? .max { return [] }
        return try pool.read { db in
            try Int64.fetchAll(
                db,
                sql: """
                    WITH candidate AS (
                        SELECT id, last_copied_at, (
                            SELECT coalesce(sum(byte_count), 0) FROM blob WHERE sha256 IN (
                                SELECT blob_sha256 FROM clip_representation WHERE clip_id = clip.id
                                UNION SELECT clip.thumbnail_sha256)
                        ) AS bytes
                        FROM clip WHERE pin_order IS NULL AND is_favorite = 0
                            AND id NOT IN (SELECT clip_id FROM clip_category)
                    ), counted AS (
                        SELECT *, sum(bytes) OVER (ORDER BY last_copied_at DESC, id DESC) AS total FROM candidate
                    )
                    SELECT id FROM counted WHERE last_copied_at < ? OR total > ?
                    """, arguments: [date?.timeIntervalSince1970 ?? 0, maxBytes ?? .max])
        }
    }

    public func removeExpired(olderThan date: Date?, maxBytes: Int?) throws {
        let ids = try expired(olderThan: date, maxBytes: maxBytes)
        guard !ids.isEmpty else { return }
        try remove("id IN (SELECT value FROM json_each(?))", ["[\(ids.map(String.init).joined(separator: ","))]"])
    }

    /// Removes every clip and everything on disk that could still contain one.
    public func eraseAll() throws {
        try remove("1", [])
        try pool.write { db in
            try db.execute(sql: "DELETE FROM source_app")
            try db.execute(sql: "INSERT INTO clip_fts(clip_fts) VALUES ('rebuild')")
        }
        blobs.removeUnknownFiles(known: [])
        try? FileManager.default.removeItem(at: backupURL)
        try pool.vacuum()
        _ = try pool.writeWithoutTransaction { try $0.checkpoint(.truncate) }
    }

    public func removeUnusedFiles() throws {
        let known = try pool.read {
            try String.fetchSet($0, sql: "SELECT sha256 FROM blob WHERE inline_data IS NULL")
        }
        blobs.removeUnknownFiles(known: known)
    }

    private func remove(_ condition: String, _ arguments: StatementArguments) throws {
        let unused = try pool.write { db in
            try db.execute(sql: "DELETE FROM clip WHERE \(condition)", arguments: arguments)
            let unused = try String.fetchAll(
                db,
                sql: """
                    SELECT sha256 FROM blob WHERE sha256 NOT IN (
                        SELECT blob_sha256 FROM clip_representation
                        UNION SELECT thumbnail_sha256 FROM clip WHERE thumbnail_sha256 IS NOT NULL)
                    """)
            for hash in unused { try db.execute(sql: "DELETE FROM blob WHERE sha256 = ?", arguments: [hash]) }
            return unused
        }
        blobs.removeFiles(unused)
    }

    // MARK: Rows

    private static let selectClip = """
        SELECT clip.*, substr(body_text, 1, 2000) AS excerpt, source_app.name AS source_name
        FROM clip LEFT JOIN source_app ON source_app.bundle_id = clip.source_bundle_id
        """

    private nonisolated func fetch(_ id: Int64, in db: Database) throws -> Clip {
        guard let row = try Row.fetchOne(db, sql: "\(Self.selectClip) WHERE clip.id = ?", arguments: [id]) else {
            throw RecordError.recordNotFound(databaseTableName: "clip", key: ["id": id.databaseValue])
        }
        return Self.clip(row)
    }

    private nonisolated func upsert(_ source: SourceApp?, in db: Database) throws {
        guard let source else { return }
        try db.execute(
            sql: """
                INSERT INTO source_app (bundle_id, name) VALUES (?, ?)
                ON CONFLICT (bundle_id) DO UPDATE SET name = excluded.name
                """, arguments: [source.bundleID, source.name])
    }

    private static func clip(_ row: Row) -> Clip {
        let bundleID: String? = row["source_bundle_id"]
        return Clip(
            id: row["id"], kind: ClipKind(rawValue: row["kind"]) ?? .text,
            origin: ClipOrigin(rawValue: row["origin"]) ?? .clipboard, title: row["title"], excerpt: row["excerpt"],
            ocrText: row["ocr_text"], source: bundleID.map { SourceApp(bundleID: $0, name: row["source_name"] ?? $0) },
            thumbnailHash: row["thumbnail_sha256"],
            lastCopiedAt: Date(timeIntervalSince1970: row["last_copied_at"]), copyCount: row["copy_count"],
            isFavorite: row["is_favorite"], isPinned: row["pin_order"] as Double? != nil)
    }
}
