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

    @Test func aScreenshotIsCopiedAndSaved() async throws {
        service.refresh()
        let bitmap = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 8, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let png = try #require(bitmap.representation(using: .png, properties: [:]))
        service.copyPicture(png)
        #expect(pasteboard.data(forType: .png) == png)
        for _ in 0..<60 where service.recent.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        #expect(service.recent.map(\.kind) == [.image])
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

    @Test func skipsTheKindsTheUserTurnedOff() async throws {
        service.settings.skippedKinds = [.url]
        #expect(ClipboardSettings(defaults: defaults).skippedKinds == [.url])
        service.refresh()
        copy("https://example.com/page")
        try await Task.sleep(for: .milliseconds(500))
        #expect(await settle() == ["last"])
        // Asking for it by hand still works.
        copy("https://example.com/other")
        try await Task.sleep(for: .milliseconds(500))
        service.saveNow()
        #expect(await titles(after: "https://example.com/other").count == 2)
    }

    @Test func aFullHistoryMakesRoomForTheNewCopy() async throws {
        let picture = Data(repeating: 7, count: 1_500_000)
        for index in 0..<2 {
            _ = try await service.store.save(
                NewClip(
                    kind: .text, contentHash: "\(index)", title: "\(index)", text: "",
                    representations: [ClipRepresentation(itemIndex: 0, type: "t", data: picture + [UInt8(index)])]),
                at: .now.addingTimeInterval(-60 + Double(index)))
        }
        #expect(await service.excess(days: 0, megabytes: 2) == 1)
        #expect(await service.excess(days: 0, megabytes: 0) == 0)
        service.settings.retentionDays = 0
        service.settings.maxHistoryMegabytes = 2
        service.refresh()
        #expect(await settle() == ["last", "1"])
    }

    @Test func resettingSettingsNeverDeletesOrSavesMore() {
        let settings = service.settings
        settings.retentionDays = 0
        settings.ignoredApps = ["com.example.bank"]
        settings.skippedKinds = [.image]
        settings.skipsSecrets = false
        settings.pastesDirectly = true
        service.pause(for: nil)
        let restored = settings.values.restored
        #expect(restored.isEnabled && restored.pausedUntil != nil)
        #expect(restored.retentionDays == 0)
        #expect(restored.ignoredApps == ["com.example.bank"])
        #expect(restored.skippedKinds == [.image])
        #expect(restored.skipsSecrets && !restored.pastesDirectly)
    }

    @Test func historyKeepsTheLastSearchOnlyWhenAsked() {
        let model = HistoryModel(service: service)
        model.query.text = "invoice"
        model.reset(wantsKeyboard: false)
        #expect(model.query.text.isEmpty)
        service.settings.keepsSearch = true
        model.query.text = "invoice"
        model.reset(wantsKeyboard: false)
        #expect(model.query.text == "invoice")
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
        // First its place says so, then it moves to the front.
        #expect(service.copiedID == one.id && service.recent.map(\.title) == ["two", "one"])
        try await Task.sleep(for: .milliseconds(1500))
        #expect(service.copiedID == nil)
        #expect(service.recent.map(\.title) == ["one", "two"])
        #expect(service.recent.map(\.copyCount) == [1, 1])
    }

    @Test func looksQuicklyWhileSomeoneWorks() {
        #expect(ClipboardService.pause(withoutInput: 1, at: .easy) == .milliseconds(250))
        #expect(ClipboardService.pause(withoutInput: 1, at: .saving) == .milliseconds(600))
        #expect(ClipboardService.pause(withoutInput: 30, at: .full) == .seconds(1))
    }

    @Test func aSecondCopyTakesTheMark() async throws {
        service.refresh()
        for text in ["one", "two"] {
            copy(text)
            _ = await titles(after: text)
        }
        let (two, one) = (service.recent[0], service.recent[1])
        #expect(await service.copy(one))
        #expect(await service.copy(two))
        #expect(service.copiedID == two.id && service.problem == nil)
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
        let model = HistoryModel(service: service)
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
