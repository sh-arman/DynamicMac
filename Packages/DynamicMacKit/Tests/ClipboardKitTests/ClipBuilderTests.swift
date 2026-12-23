import AppKit
import PersistenceKit
import PlatformKit
import Testing

@testable import ClipboardKit

struct ClipBuilderTests {
    @Test(arguments: [
        ("hello there", ClipKind.text), ("https://example.com/a?b=c", .url), ("mailto:someone@example.com", .url),
        ("file:///etc/passwd", .text), ("javascript:alert(1)", .text), ("#FF8800", .color), ("#abc", .color),
        ("rgb(10, 20, 30)", .color), ("123456", .text), ("add", .text),
        ("func run() {\n    print(1)\n}", .code), ("{\n  \"a\": 1\n}", .code),
        ("SELECT id FROM clip WHERE a != b;", .code), ("Dear team,\n\nthe meeting moved to Friday.", .text),
    ])
    func recognizesKinds(_ text: String, _ kind: ClipKind) {
        #expect(TextClassifier.kind(of: text, isRich: false) == kind)
    }

    @Test(arguments: [
        "file:///etc/passwd", "x-apple.systempreferences:foo", "https://", "https://a b", "ftp://example.com",
    ])
    func opensOnlyWebLinks(_ text: String) {
        #expect(TextClassifier.webURL(text) == nil)
    }

    // Made-up values in the right shape.
    @Test(arguments: [
        "-----BEGIN OPENSSH PRIVATE KEY-----\nabc", "key AKIAABCDEFGHIJKLMNOP",
        "ghp_" + String(repeating: "a", count: 36),
        "xoxb-1234567890-abc", "DB_PASSWORD=hunter2hunter2", "4111 1111 1111 1111", "4111111111111111",
        "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.abcdefghijklmnop",
    ])
    func findsSecrets(_ text: String) {
        #expect(SecretDetector.containsSecret(text))
    }

    @Test(arguments: [
        "hello", "1735000000000", "Order 4111 1111 1111 1112", "+1 407 555 0100 555 0199", "let token = next()",
        "3.14159265358979323846", "a commit 0123456789abcdef0123456789abcdef01234567",
    ])
    func leavesOrdinaryTextAlone(_ text: String) {
        #expect(!SecretDetector.containsSecret(text))
    }

    @Test(arguments: ["4 1-1 a_B= ", "\n", "-eyJ", " ", "A", "4 "])
    func detectorStaysFastOnLargeText(_ part: String) {
        let text = String(repeating: part, count: 200_000)
        let elapsed = ContinuousClock().measure { _ = SecretDetector.containsSecret(text) }
        #expect(elapsed < .seconds(2))
    }

    @Test func rejectsSecretsAndEmptyText() {
        func build(_ text: String, skipsSecrets: Bool = true) throws(SkipReason) -> NewClip {
            try ClipBuilder.build(
                PasteboardContent(items: [[PasteboardReader.text: Data(text.utf8)]]), source: nil,
                skipsSecrets: skipsSecrets)
        }
        #expect(throws: SkipReason.looksSecret) { try build("4111111111111111") }
        #expect(throws: SkipReason.nothingToSave) { try build(" \n ") }
        #expect(throws: Never.self) { try build("4111111111111111", skipsSecrets: false) }
    }

    @Test func storesPasteboardTIFFAsPNGWithAThumbnail() throws {
        let bitmap = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 900, pixelsHigh: 300, bitsPerSample: 8, samplesPerPixel: 4,
                hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let tiff = try #require(bitmap.tiffRepresentation)
        let clip = try ClipBuilder.build(
            PasteboardContent(items: [[PasteboardReader.tiff: tiff]]), source: nil, skipsSecrets: true)
        #expect(clip.kind == .image)
        let withAddress = [PasteboardReader.tiff: tiff, PasteboardReader.url: Data("https://example.com/a.png".utf8)]
        let copied = try ClipBuilder.build(PasteboardContent(items: [withAddress]), source: nil, skipsSecrets: true)
        #expect(copied.kind == .image)
        #expect(clip.title == "Image 900 × 300")
        #expect(clip.representations.map(\.type) == [PasteboardReader.png])
        #expect(ImageTools.size(of: try #require(clip.thumbnail))?.width == 640)
    }

    @Test func damagedImageIsNotSaved() {
        #expect(ClipBuilder.image(Data("not an image".utf8), type: PasteboardReader.png, origin: .clipboard) == nil)
    }

    @Test func parsesColors() {
        #expect(ColorValue("#FF0000") == ColorValue("rgb(255, 0, 0)"))
        #expect(ColorValue("#f00") == ColorValue("#ff0000ff"))
        #expect(ColorValue("rgb(300, 0, 0)") == nil)
        #expect(ColorValue("#ggg") == nil)
    }
}
