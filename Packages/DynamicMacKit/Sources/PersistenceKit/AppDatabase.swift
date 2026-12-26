import CoreKit
import Foundation
import GRDB

public struct AppDatabase: Sendable {
    public static let fileName = "DynamicMac.sqlite"
    public static let backupFileName = "DynamicMac.backup.sqlite"

    let pool: DatabasePool
    public let directory: URL
    var backupURL: URL { directory.appending(path: Self.backupFileName) }

    public static func open(in directory: URL) throws(StorageError) -> AppDatabase {
        try open(in: directory, migrator: Schema.migrator)
    }

    static func open(in directory: URL, migrator: DatabaseMigrator) throws(StorageError) -> AppDatabase {
        let pool: DatabasePool
        let applied: Set<String>
        let isSuperseded: Bool
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            var configuration = Configuration()
            // Overwrites deleted content, so an erased clip does not linger in the file.
            configuration.prepareDatabase { try $0.execute(sql: "PRAGMA secure_delete = ON") }
            // Lets a checkpoint wait for a reader instead of giving up.
            configuration.busyMode = .timeout(1)
            let file = directory.appending(path: fileName).path(percentEncoded: false)
            pool = try DatabasePool(path: file, configuration: configuration)
            (applied, isSuperseded) = try pool.read { db in
                (try migrator.appliedIdentifiers(db), try migrator.hasBeenSuperseded(db))
            }
        } catch {
            throw .cannotOpen(reason: error.localizedDescription)
        }
        guard !isSuperseded else { throw .newerSchema }

        do {
            let backupURL = directory.appending(path: backupFileName)
            if applied.isSuperset(of: migrator.migrations) {
                // The last migration has proved itself, so do not keep a second copy of the user's data.
                try? FileManager.default.removeItem(at: backupURL)
            } else if !applied.isEmpty {
                try pool.backup(to: DatabaseQueue(path: backupURL.path(percentEncoded: false)))
                Log.persistence.notice("Backed up the database before migrating")
            }
            try migrator.migrate(pool)
        } catch {
            throw .migrationFailed(reason: error.localizedDescription)
        }
        let database = AppDatabase(pool: pool, directory: directory)
        // Makes up for one that did not finish before the app quit.
        database.foldLog()
        return database
    }

    /// Whether SQLite can read every page of the file.
    public func isIntact() async -> Bool {
        (try? await pool.read { try String.fetchOne($0, sql: "PRAGMA quick_check(1)") }) == "ok"
    }

    /// Call after deleting. The change log beside the database and the backup can both still hold the old content.
    func removeTraces() {
        try? FileManager.default.removeItem(at: backupURL)
        foldLog()
    }

    /// Writes the log into the database, which overwrites what was deleted, and empties it.
    func foldLog() {
        do {
            _ = try pool.writeWithoutTransaction { try $0.checkpoint(.truncate) }
        } catch {
            Log.persistence.error("Checkpoint: \(String(describing: error), privacy: .private)")
        }
    }
}
