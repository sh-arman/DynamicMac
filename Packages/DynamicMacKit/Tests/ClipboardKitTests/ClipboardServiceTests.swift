import AppKit
import PersistenceKit
import PlatformKit
import Testing

@testable import ClipboardKit

private nonisolated final class FakeKeyPoster: KeyPoster {
    let isAllowed: Bool
    init(isAllowed: Bool) { self.isAllowed = isAllowed }
    func requestAccess() {}
    func paste() {}
}

/// Uses a private pasteboard, never the user's.
@Suite(.serialized) final class ClipboardServiceTests {
    private let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    private let pasteboard = NSPasteboard.withUniqueName()
    private let defaults: UserDefaults
    private let service: ClipboardService

    init() throws {
        defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let settings = ClipboardSettings(defaults: defaults)
        settings.isEnabled = true
        settings.ignoredApps = []
        service = ClipboardService(
            store: try ClipStore(database: AppDatabase.open(in: directory)), settings: settings, pasteboard: pasteboard,
            keyPoster: FakeKeyPoster(isAllowed: false))
    }

    isolated deinit {
        service.settings.isEnabled = false
        service.refresh()
        pasteboard.releaseGlobally()
        try? FileManager.default.removeItem(at: directory)
    }

    private func copy(_ text: String, marker: String? = nil) {
        // Older markers are not valid type identifiers, so they only work through this interface.
        pasteboard.declareTypes([.string] + [marker].compactMap { $0.map { .init($0) } }, owner: nil)
        pasteboard.setString(text, forType: .string)
    }

    private func titles(after text: String? = nil) async -> [String] {
        for _ in 0..<60 where text == nil || service.recent.first?.title != text {
            try? await Task.sleep(for: .milliseconds(50))
            if text == nil { break }
        }
        return service.recent.map(\.title)
    }

    /// Copies something ordinary afterwards, so the test knows the watcher has moved on.
    private func settle() async -> [String] {
        copy("last")
        return await titles(after: "last")
    }

    @Test func savesNewCopiesButNotWhatWasThereBefore() async {
        copy("before")
        service.refresh()
        copy("after")
        #expect(await titles(after: "after") == ["after"])
    }

    @Test(arguments: PasteboardReader.privateMarkers.sorted())
    func neverSavesMarkedCopies(_ marker: String) async throws {
        service.refresh()
        copy("private", marker: marker)
        try await Task.sleep(for: .milliseconds(400))
        #expect(await settle() == ["last"])
    }

    @Test func savesNothingWhilePausedOrOff() async throws {
        service.refresh()
        service.pause(for: nil)
        #expect(service.status == .paused)
        copy("paused")
        try await Task.sleep(for: .milliseconds(400))
        service.resume()
        #expect(await settle() == ["last"])
        service.settings.isEnabled = false
        service.refresh()
        #expect(service.status == .off)
        copy("off")
        try await Task.sleep(for: .milliseconds(400))
        #expect(service.recent.map(\.title) == ["last"])
    }

    @Test func pauseEndsByItself() async throws {
        service.refresh()
        service.pause(for: 0.3)
        try await Task.sleep(for: .milliseconds(900))
        #expect(service.status == .watching)
    }

    @Test func pauseSurvivesARelaunch() {
        service.pause(for: nil)
        #expect(ClipboardSettings(defaults: defaults).pausedUntil != nil)
    }

    @Test func ignoresAppsOnTheList() async throws {
        let app = try #require(NSWorkspace.shared.frontmostApplication?.bundleIdentifier)
        service.settings.ignoredApps = [app]
        service.refresh()
        copy("ignored")
        try await Task.sleep(for: .milliseconds(500))
        service.settings.ignoredApps = []
        #expect(await settle() == ["last"])
    }

    @Test func copyingFromHistoryDoesNotCreateANewClip() async throws {
        service.refresh()
        copy("one")
        _ = await titles(after: "one")
        copy("two")
        _ = await titles(after: "two")
        let one = try #require(service.recent.last)
        #expect(await service.copy(one))
        #expect(pasteboard.string(forType: .string) == "one")
        try await Task.sleep(for: .milliseconds(500))
        #expect(service.recent.map(\.title) == ["one", "two"])
        #expect(service.recent.map(\.copyCount) == [1, 1])
    }

    @Test func plainTextCopyDropsFormatting() async throws {
        service.refresh()
        pasteboard.clearContents()
        let item = NSPasteboardItem()
        item.setString("styled", forType: .string)
        item.setData(Data("<b>styled</b>".utf8), forType: .html)
        pasteboard.writeObjects([item])
        _ = await titles(after: "styled")
        let clip = try #require(service.recent.first)
        #expect(clip.kind == .richText)
        await service.copy(clip)
        #expect(pasteboard.data(forType: .html) != nil)
        await service.copy(clip, plainText: true)
        #expect(pasteboard.data(forType: .html) == nil)
        #expect(pasteboard.string(forType: .string) == "styled")
    }

    @Test func fileClipsPointToTheFileAndReportAMissingOne() async throws {
        let file = directory.appending(path: "note.txt")
        try Data("x".utf8).write(to: file)
        service.refresh()
        pasteboard.clearContents()
        pasteboard.writeObjects([file as NSURL])
        _ = await titles(after: "note.txt")
        let clip = try #require(service.recent.first)
        #expect(clip.kind == .file)
        #expect(await service.copy(clip))
        try FileManager.default.removeItem(at: file)
        #expect(await !service.copy(clip))
    }

    @Test func skipsItemsOverTheLimit() async throws {
        service.settings.maxItemMegabytes = 1
        service.refresh()
        copy(String(repeating: "a", count: 1_500_000))
        try await Task.sleep(for: .milliseconds(500))
        #expect(await settle() == ["last"])
    }

    @Test func erasingEmptiesTheHistory() async {
        service.refresh()
        copy("one")
        _ = await titles(after: "one")
        await service.eraseAll()
        #expect(service.recent.isEmpty)
        #expect(service.problem == nil)
    }

    @Test func historySelectionFollowsKeysAndDeletes() async throws {
        service.refresh()
        for text in ["one", "two", "three"] {
            copy(text)
            _ = await titles(after: text)
        }
        let model = HistoryModel(service: service) {}
        await model.load()
        #expect(model.selected?.title == "three")
        model.move(by: 1)
        #expect(model.selected?.title == "two")
        await service.delete(try #require(model.selected))
        await model.load()
        #expect(model.selected?.title == "one")
        model.move(by: 5)
        #expect(model.selected?.title == "one")
        model.query.text = "thr"
        await model.load()
        #expect(model.clips.map(\.title) == ["three"])
        #expect(model.selected?.title == "three")
    }
}
