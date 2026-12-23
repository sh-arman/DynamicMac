import Foundation
import GRDB

public struct TrayRecord: Sendable, Identifiable, Hashable {
    public enum Location: Sendable, Hashable {
        /// A file that belongs to the user.
        case bookmark(Data)
        /// A file the app saved itself, such as a dropped image, as `folder/name`.
        case owned(String)
    }

    public let id: Int64
    public let name: String
    public let type: String
    public let location: Location
    public let isPinned: Bool
    public let addedAt: Date
}

public struct TrayStore: Sendable {
    private let pool: DatabasePool
    private let database: AppDatabase
    /// Holds files the app saved itself.
    public let directory: URL

    public init(database: AppDatabase) throws {
        pool = database.pool
        self.database = database
        directory = database.directory.appending(path: "Tray")
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    public func items() async throws -> [TrayRecord] {
        try await pool.read { db in
            try Row.fetchAll(db, sql: "SELECT * FROM tray_item ORDER BY is_pinned DESC, sort_order").map { row in
                let location: TrayRecord.Location =
                    if let bookmark = row["bookmark"] as Data? { .bookmark(bookmark) } else {
                        .owned(row["owned_path"])
                    }
                return TrayRecord(
                    id: row["id"], name: row["display_name"], type: row["uti"], location: location,
                    isPinned: row["is_pinned"], addedAt: Date(timeIntervalSince1970: row["added_at"]))
            }
        }
    }

    public func add(name: String, type: String, location: TrayRecord.Location) async throws {
        let (bookmark, owned): (Data?, String?) =
            switch location {
            case .bookmark(let data): (data, nil)
            case .owned(let name): (nil, name)
            }
        try await pool.write { db in
            try db.execute(
                sql: """
                    INSERT INTO tray_item (bookmark, owned_path, display_name, uti, sort_order, added_at)
                    VALUES (?, ?, ?, ?, (SELECT coalesce(max(sort_order), 0) + 1 FROM tray_item), ?)
                    """,
                arguments: [bookmark, owned, name, type, Date.now.timeIntervalSince1970])
        }
    }

    public func setPinned(_ isPinned: Bool, _ id: Int64) async throws {
        try await pool.write {
            try $0.execute(sql: "UPDATE tray_item SET is_pinned = ? WHERE id = ?", arguments: [isPinned, id])
        }
    }

    /// Removes the item from the tray. The user's own file is never touched.
    @concurrent public func remove(_ item: TrayRecord) async throws {
        try await pool.write { try $0.execute(sql: "DELETE FROM tray_item WHERE id = ?", arguments: [item.id]) }
        database.removeTraces()
        if case .owned(let name) = item.location {
            try? FileManager.default.removeItem(at: Self.folder(of: name, in: directory))
        }
    }

    /// A new private folder, so two dropped files with the same name can never replace each other.
    public func makeFolder() throws -> URL {
        let folder = directory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return folder
    }

    /// Deletes saved files that no item uses, left by a crash or an interrupted drop.
    public func removeUnusedFiles() async throws {
        let used = Set(
            try await items().compactMap { item -> String? in
                if case .owned(let name) = item.location {
                    name.split(separator: "/").first.map(String.init)
                } else {
                    nil
                }
            })
        for file in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        where !used.contains(file.lastPathComponent) {
            try FileManager.default.removeItem(at: file)
        }
    }

    private static func folder(of name: String, in directory: URL) -> URL {
        directory.appending(path: String(name.split(separator: "/").first ?? "missing"))
    }
}
