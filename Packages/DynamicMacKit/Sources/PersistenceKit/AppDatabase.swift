import CoreKit
import Foundation
import GRDB

public struct AppDatabase: Sendable {
    public static let fileName = "DynamicMac.sqlite"
    public static let backupFileName = "DynamicMac.backup.sqlite"

    let pool: DatabasePool

    public static func open(in directory: URL) throws(PersistenceError) -> AppDatabase {
        try open(in: directory, migrator: Schema.migrator)
    }

    static func open(in directory: URL, migrator: DatabaseMigrator) throws(PersistenceError) -> AppDatabase {
        let pool: DatabasePool
        let applied: Set<String>
        let isSuperseded: Bool
        do {
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            pool = try DatabasePool(path: directory.appending(path: fileName).path(percentEncoded: false))
            (applied, isSuperseded) = try pool.read { db in
                (try migrator.appliedIdentifiers(db), try migrator.hasBeenSuperseded(db))
            }
        } catch {
            throw .cannotOpen(reason: error.localizedDescription)
        }
        guard !isSuperseded else { throw .newerSchema }

        do {
            if !applied.isEmpty, !applied.isSuperset(of: migrator.migrations) {
                let backupURL = directory.appending(path: backupFileName)
                try pool.backup(to: DatabaseQueue(path: backupURL.path(percentEncoded: false)))
                Log.persistence.notice("Backed up the database before migrating")
            }
            try migrator.migrate(pool)
        } catch {
            throw .migrationFailed(reason: error.localizedDescription)
        }
        return AppDatabase(pool: pool)
    }
}
