import AppKit
import CoreKit
import GRDB
import Testing

@testable import PersistenceKit
@testable import TrayKit

final class TrayServiceTests {
    private let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let pasteboard = NSPasteboard.withUniqueName()
    private let tray: TrayService

    init() throws {
        tray = TrayService(
            store: try TrayStore(database: AppDatabase.open(in: directory)), pasteboard: pasteboard,
            settings: TraySettings(defaults: try #require(UserDefaults(suiteName: "TrayTests.\(UUID().uuidString)"))))
    }

    isolated deinit {
        pasteboard.releaseGlobally()
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeFile(_ name: String) throws -> URL {
        let url = directory.appending(path: name)
        try Data(name.utf8).write(to: url)
        return url
    }

    private func drop(_ objects: [any NSPasteboardWriting], expecting count: Int) async throws {
        pasteboard.clearContents()
        pasteboard.writeObjects(objects)
        #expect(tray.accept(pasteboard))
        for _ in 0..<60 where tray.items.count < count { try await Task.sleep(for: .milliseconds(50)) }
        #expect(tray.items.count == count)
    }

    @Test func keepsDroppedFilesOnce() async throws {
        let files = try [makeFile("a.txt"), makeFile("b.txt")]
        try await drop(files.map { $0 as NSURL }, expecting: 2)
        #expect(tray.items.map(\.record.name) == ["a.txt", "b.txt"])
        try await drop([files[0] as NSURL], expecting: 2)
    }

    @Test func removingAnItemLeavesTheUsersFile() async throws {
        let file = try makeFile("a.txt")
        try await drop([file as NSURL], expecting: 1)
        await tray.remove(tray.items)
        #expect(tray.items.isEmpty)
        #expect(FileManager.default.fileExists(atPath: file.path()))
    }

    @Test func aFailedChangeIsTold() async throws {
        try await drop([try makeFile("a.txt") as NSURL], expecting: 1)
        try await AppDatabase.open(in: directory).pool.write {
            try $0.execute(
                sql: "CREATE TRIGGER keep BEFORE DELETE ON tray_item BEGIN SELECT RAISE(ABORT, 'kept'); END")
        }
        await tray.remove(tray.items)
        #expect(tray.items.count == 1 && tray.problem != nil)
        await tray.reload()
        #expect(tray.problem == nil)
    }

    @Test func showsAMissingFileInsteadOfDroppingIt() async throws {
        let file = try makeFile("a.txt")
        try await drop([file as NSURL], expecting: 1)
        try FileManager.default.removeItem(at: file)
        await tray.reload()
        #expect(tray.items.count == 1)
        #expect(tray.items[0].file == nil)
    }

    @Test func savesDroppedText() async throws {
        try await drop(["some text" as NSString], expecting: 1)
        let url = try #require(tray.items.first?.url)
        #expect(try String(contentsOf: url, encoding: .utf8) == "some text")
    }

    @Test func oldItemsLeaveOnlyWhenAsked() async throws {
        try await drop(try [makeFile("a.txt"), makeFile("b.txt")].map { $0 as NSURL }, expecting: 2)
        await tray.setPinned(true, [tray.items[0]])
        try await AppDatabase.open(in: directory).pool.write {
            try $0.execute(sql: "UPDATE tray_item SET added_at = added_at - 200000")
        }
        await tray.reload()
        #expect(tray.items.count == 2)
        tray.settings.keepDays = 7
        await tray.reload()
        #expect(tray.items.count == 2)
        tray.settings.keepDays = 1
        await tray.reload()
        #expect(tray.items.map(\.record.name) == ["a.txt"])
        #expect(FileManager.default.fileExists(atPath: directory.appending(path: "b.txt").path()))
    }

    @Test func clearKeepsPinnedItems() async throws {
        try await drop(try [makeFile("a.txt"), makeFile("b.txt")].map { $0 as NSURL }, expecting: 2)
        await tray.setPinned(true, [tray.items[1]])
        await tray.clear()
        #expect(tray.items.map(\.record.name) == ["b.txt"])
    }

    @Test func selectionPicksWhatADragTakes() async throws {
        let names = ["a.txt", "b.txt", "c.txt"]
        try await drop(try names.map(makeFile).map { $0 as NSURL }, expecting: 3)
        tray.click(tray.items[0], extends: false)
        tray.click(tray.items[1], extends: true)
        #expect(tray.targets(for: tray.items[0]).map(\.record.name) == ["a.txt", "b.txt"])
        #expect(tray.targets(for: tray.items[2]).map(\.record.name) == ["c.txt"])
    }

    @Test func refusesAnEmptyDrop() {
        pasteboard.clearContents()
        #expect(!tray.accept(pasteboard))
    }
}
