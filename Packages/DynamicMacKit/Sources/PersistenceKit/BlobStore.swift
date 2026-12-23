import CryptoKit
import Foundation
import GRDB

/// Content-addressed storage: small values live in the database, large ones in private files.
struct BlobStore: Sendable {
    static let inlineLimit = 64 * 1024

    struct Entry: Sendable {
        let hash: String
        let byteCount: Int
        let inline: Data?
    }

    let directory: URL

    init(directory: URL) throws {
        self.directory = directory
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }

    /// Writes the file before the row that points to it, so a crash can only leave an unused file.
    func prepare(_ data: Data) throws -> Entry {
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard data.count > Self.inlineLimit else { return Entry(hash: hash, byteCount: data.count, inline: data) }
        let url = file(hash)
        if !FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
            try data.write(to: url, options: .atomic)
            try FileManager.default.setAttributes(
                [.posixPermissions: 0o600], ofItemAtPath: url.path(percentEncoded: false))
        }
        return Entry(hash: hash, byteCount: data.count, inline: nil)
    }

    func insert(_ entry: Entry, at date: Date, in db: Database) throws {
        try db.execute(
            sql: """
                INSERT INTO blob (sha256, byte_count, inline_data, created_at) VALUES (?, ?, ?, ?)
                ON CONFLICT DO NOTHING
                """,
            arguments: [entry.hash, entry.byteCount, entry.inline, date.timeIntervalSince1970])
    }

    func data(_ hash: String, in db: Database) throws -> Data? {
        guard let row = try Row.fetchOne(db, sql: "SELECT inline_data FROM blob WHERE sha256 = ?", arguments: [hash])
        else { return nil }
        if let inline = row["inline_data"] as Data? { return inline }
        return try? Data(contentsOf: file(hash))
    }

    func removeFiles(_ hashes: [String]) {
        for hash in hashes { try? FileManager.default.removeItem(at: file(hash)) }
    }

    /// Deletes files left behind by a crash between writing a file and its row.
    func removeUnknownFiles(known: Set<String>) {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for file in files where !known.contains(file.lastPathComponent) {
            try? FileManager.default.removeItem(at: file)
        }
    }

    private func file(_ hash: String) -> URL { directory.appending(path: hash) }
}
