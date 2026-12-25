import Foundation
import Observation
import Testing

@testable import CleanKit

/// Works in a folder of its own that stands for the home folder. Its "Trash" is a folder too.
struct CleanKitTests {
    private let home: URL
    private let trash: URL
    private let defaults: UserDefaults
    private let files = FileManager.default

    init() throws {
        home = URL.temporaryDirectory.resolvingSymlinksInPath().appending(path: "clean-\(UUID().uuidString)")
        trash = home.appending(path: ".Trash")
        try files.createDirectory(at: trash, withIntermediateDirectories: true)
        defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
    }

    private func makeCleaner() -> Cleaner {
        let trash = trash
        return Cleaner(
            defaults: defaults, home: home,
            trash: { try FileManager.default.moveItem(at: $0, to: trash.appending(path: $0.lastPathComponent)) })
    }

    @discardableResult private func file(_ path: String, megabytes: Int = 0, days: Double = 0) throws -> URL {
        let url = home.appending(path: path)
        try files.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 1, count: megabytes * 1_000_000 + 10).write(to: url)
        let date = Date.now.addingTimeInterval(-days * 86400)
        try files.setAttributes([.modificationDate: date], ofItemAtPath: url.path(percentEncoded: false))
        return url
    }

    private func exists(_ url: URL) -> Bool { files.fileExists(atPath: url.path(percentEncoded: false)) }

    private func finish(_ cleaner: Cleaner) async throws {
        for _ in 0..<500 where cleaner.isBusy { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!cleaner.isBusy)
    }

    @Test func cachesOfTheSystemAndOfOpenAppsStay() async throws {
        defer { try? files.removeItem(at: home) }
        for name in ["org.sample.closed", "com.apple.Sample", "org.sample.open", "Vendor", "CloudKit"] {
            try file("Library/Caches/\(name)/data", megabytes: 2)
        }
        try file("Library/Caches/tiny/data")
        let folder = home.appending(path: "Library/Caches")
        let rules = CleanRules(running: ["org.sample.open", "com.vendor.editor"])
        let found = try await CleanScan.items(of: .caches, in: folder, rules: rules)
        #expect(found.map(\.url.lastPathComponent) == ["org.sample.closed"])
        #expect(found.first.map { $0.size >= 2_000_000 && $0.isSuggested } == true)
    }

    @Test func onlyOldLogsAndDownloadsAreFound() async throws {
        defer { try? files.removeItem(at: home) }
        try file("Library/Logs/App/old.log", days: 20)
        try file("Library/Logs/App/new.log", days: 1)
        let logs = try await CleanScan.items(of: .logs, in: home.appending(path: "Library/Logs"), rules: CleanRules())
        #expect(logs.map(\.url.lastPathComponent) == ["old.log"])
        // Files that were just added to a folder count as new, whatever date they carry.
        try file("Downloads/old.dmg", days: 400)
        let folder = home.appending(path: "Downloads")
        #expect(try await CleanScan.items(of: .downloads, in: folder, rules: CleanRules()).isEmpty)
        try file("Downloads/report.pdf")
        try file("Downloads/film.crdownload")
        let later = Date.now.addingTimeInterval(10 * 86400)
        let soon = try await CleanScan.items(of: .downloads, in: folder, rules: CleanRules(), now: later)
        #expect(soon.map(\.url.lastPathComponent) == ["old.dmg"])
        let muchLater = Date.now.addingTimeInterval(100 * 86400)
        let all = try await CleanScan.items(of: .downloads, in: folder, rules: CleanRules(), now: muchLater)
        #expect(Set(all.map(\.url.lastPathComponent)) == ["old.dmg", "report.pdf"])
        #expect(all.filter(\.isSuggested).map(\.url.lastPathComponent) == ["old.dmg"])
    }

    @Test func largeFilesAreNeverSelectedOnTheirOwn() async throws {
        defer { try? files.removeItem(at: home) }
        try file("Movies/large.mov", megabytes: 60)
        try file("Movies/small.mov", megabytes: 1)
        try file("Library/large.db", megabytes: 60)
        try file("Pictures/Photos.app/large", megabytes: 60)
        let outside = try file("../\(home.lastPathComponent)-outside/large.mov", megabytes: 60)
        defer { try? files.removeItem(at: outside.deletingLastPathComponent()) }
        try files.createSymbolicLink(
            at: home.appending(path: "Movies/link"), withDestinationURL: outside.deletingLastPathComponent())
        let cleaner = makeCleaner()
        cleaner.settings.largeMegabytes = 50
        #expect(cleaner.allow(home, for: .large) == nil)
        cleaner.scan()
        try await finish(cleaner)
        #expect(cleaner.items.map(\.url.lastPathComponent) == ["large.mov"])
        #expect(cleaner.items.first?.url.pathComponents.contains("link") == false)
        #expect(cleaner.selection.isEmpty)
        cleaner.clean()
        #expect(cleaner.phase == .review)
    }

    @Test func onlyWhatIsSelectedMovesToTheTrash() async throws {
        defer { try? files.removeItem(at: home) }
        let kept = try file("Library/Logs/kept.log", days: 30)
        let gone = try file("Library/Logs/gone.log", days: 30)
        let changed = try file("Library/Logs/changed.log", days: 30)
        let cleaner = makeCleaner()
        #expect(cleaner.allow(home.appending(path: "Library/Logs"), for: .logs) == nil)
        cleaner.scan()
        try await finish(cleaner)
        #expect(cleaner.phase == .review && cleaner.items.count == 3 && cleaner.selection.count == 3)
        #expect(exists(gone))
        cleaner.selection = Set(cleaner.items.map(\.url).filter { $0.lastPathComponent != "kept.log" })
        try file("Library/Logs/changed.log")
        cleaner.clean()
        try await finish(cleaner)
        #expect(cleaner.phase == .finished)
        #expect(exists(kept) && exists(changed) && !exists(gone))
        #expect(exists(trash.appending(path: "gone.log")))
        #expect(cleaner.removed.count == 1 && cleaner.failures.map(\.name) == ["changed.log"])
        #expect(cleaner.settings.log.first?.count == 1 && cleaner.settings.log.first?.failures == 1)
        #expect(cleaner.settings.values.restored.folders.count == 1)
    }

    @Test func aFolderReplacedByALinkIsRefused() async throws {
        defer { try? files.removeItem(at: home) }
        try file("Library/Logs/App/old.log", days: 30)
        let folder = home.appending(path: "Library/Logs")
        let item = try #require(try await CleanScan.items(of: .logs, in: folder, rules: CleanRules()).first)
        // The same folder, now outside and reached through a link: even the file is the same one.
        try files.moveItem(at: folder.appending(path: "App"), to: home.appending(path: "Private"))
        try files.createSymbolicLink(
            at: folder.appending(path: "App"), withDestinationURL: home.appending(path: "Private"))
        await #expect(throws: CleanScan.Refusal.outside) {
            try await CleanScan.remove(item, from: folder, running: []) { _ in Issue.record("Must not get here") }
        }
        #expect(exists(home.appending(path: "Private/old.log")))
    }

    @Test func placesWithNeededFilesAreRefused() throws {
        defer { try? files.removeItem(at: home) }
        func isAllowed(_ path: String, _ kind: CleanKind) -> Bool {
            CleanScan.isAllowed(home.appending(path: path), for: kind, home: home)
        }
        #expect(isAllowed("Library/Caches", .caches) && isAllowed("Library/Logs", .logs))
        #expect(!isAllowed("Library", .caches) && !isAllowed("Library/Caches/one", .caches))
        #expect(!isAllowed("Library/Logs", .caches) && !isAllowed("Documents", .logs))
        #expect(isAllowed("Downloads", .downloads) && isAllowed("Movies/2025", .large))
        #expect(!isAllowed("Library/Mail", .large) && !isAllowed(".ssh", .large))
        #expect(CleanScan.isAllowed(home, for: .large, home: home))
        #expect(!CleanScan.isAllowed(home, for: .downloads, home: home))
        for path in ["/", "/System", "/Library", "/Applications", "/Users", "/Volumes", "/private/var"] {
            #expect(!CleanScan.isAllowed(URL(filePath: path), for: .large, home: home), "\(path)")
        }
        #expect(makeCleaner().allow(URL(filePath: "/System"), for: .large) != nil)
    }

    @Test func cancellingAScanLeavesNothingBehind() async throws {
        defer { try? files.removeItem(at: home) }
        try file("Library/Logs/old.log", days: 30)
        let cleaner = makeCleaner()
        #expect(cleaner.allow(home.appending(path: "Library/Logs"), for: .logs) == nil)
        cleaner.scan()
        cleaner.cancel()
        try await finish(cleaner)
        #expect(cleaner.phase == .start && cleaner.items.isEmpty && cleaner.selection.isEmpty)
    }

    @Test func aQuickCleanLeavesTheUsersFilesAlone() async throws {
        defer { try? files.removeItem(at: home) }
        let cleaner = makeCleaner()
        cleaner.beginQuick()
        try await finish(cleaner)
        #expect(cleaner.isQuick && cleaner.needsQuickFolder)
        let log = try file("Library/Logs/old.log", days: 30)
        let installer = try file("Downloads/old.dmg", days: 30)
        #expect(cleaner.allow(home.appending(path: "Library/Logs"), for: .logs) == nil)
        #expect(cleaner.allow(home.appending(path: "Downloads"), for: .downloads) == nil)
        cleaner.beginQuick()
        // Stopped in time, nothing goes.
        cleaner.endQuick()
        try await finish(cleaner)
        #expect(cleaner.phase == .start && exists(log))
        cleaner.beginQuick()
        try await finish(cleaner)
        #expect(!cleaner.needsQuickFolder)
        #expect(cleaner.phase == .finished && cleaner.removed.count == 1 && !exists(log) && exists(installer))
        cleaner.endQuick()
        #expect(!cleaner.isQuick && cleaner.phase == .start)
        // The page looks everywhere again.
        cleaner.scan()
        #expect(!cleaner.isQuick)
        try await finish(cleaner)
    }

    @Test func viewsHearThatTheWorkIsOver() async throws {
        defer { try? files.removeItem(at: home) }
        let cleaner = makeCleaner()
        cleaner.beginQuick()
        try await confirmation { changed in
            withObservationTracking {
                #expect(cleaner.isBusy)
            } onChange: {
                changed()
            }
            try await finish(cleaner)
        }
        cleaner.endQuick()
    }
}
