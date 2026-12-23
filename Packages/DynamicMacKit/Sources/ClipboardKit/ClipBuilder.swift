import CryptoKit
import Foundation
import PersistenceKit
import PlatformKit
import UniformTypeIdentifiers

/// Turns pasteboard content into a clip. Runs off the main thread.
nonisolated enum ClipBuilder {
    /// How this app stores a copied file: a reference, never a second copy of the file.
    static let bookmarkType = "io.github.sh-arman.DynamicMac.bookmark"
    static let fileURLType = UTType.fileURL.identifier

    static func build(_ content: PasteboardContent, source: SourceApp?, skipsSecrets: Bool) throws(SkipReason)
        -> NewClip
    {
        var clip: NewClip
        if !content.files.isEmpty {
            clip = files(content.files)
        } else if let text = text(PasteboardReader.text, in: content) {
            if skipsSecrets, SecretDetector.containsSecret(text) { throw .looksSecret }
            clip = textClip(text, content)
        } else if let image = image(in: content) {
            // A picture copied from a website also brings its address, so the picture comes first.
            clip = image
        } else if let url = text(PasteboardReader.url, in: content) {
            if skipsSecrets, SecretDetector.containsSecret(url) { throw .looksSecret }
            clip = textClip(url, content)
        } else {
            throw .nothingToSave
        }
        clip.source = source
        return clip
    }

    /// A screenshot or picture that is not on the pasteboard.
    static func image(_ data: Data, type: String, origin: ClipOrigin, title: String? = nil) -> NewClip? {
        // TIFF from the pasteboard is uncompressed, so keep it as PNG.
        let isTIFF = type == PasteboardReader.tiff
        guard let size = ImageTools.size(of: data), let stored = isTIFF ? ImageTools.png(from: data) : data else {
            return nil
        }
        return NewClip(
            kind: .image, origin: origin, contentHash: hash("image", stored),
            title: title ?? "Image \(Int(size.width)) × \(Int(size.height))", text: "",
            thumbnail: ImageTools.thumbnail(of: stored, maxPixels: 640),
            representations: [
                ClipRepresentation(itemIndex: 0, type: isTIFF ? PasteboardReader.png : type, data: stored)
            ])
    }

    private static func image(in content: PasteboardContent) -> NewClip? {
        for item in content.items {
            for type in PasteboardReader.imageTypes {
                if let data = item[type], let clip = image(data, type: type, origin: .clipboard) { return clip }
            }
        }
        return nil
    }

    private static func text(_ type: String, in content: PasteboardContent) -> String? {
        let text = content.items.compactMap { $0[type] }.map { String(decoding: $0, as: UTF8.self) }.joined(
            separator: "\n")
        return text.contains { !$0.isWhitespace } ? text : nil
    }

    private static func textClip(_ text: String, _ content: PasteboardContent) -> NewClip {
        let isRich = content.items.contains { item in PasteboardReader.richTypes.contains { item[$0] != nil } }
        let kind = TextClassifier.kind(of: text, isRich: isRich)
        let representations = content.items.enumerated().flatMap { index, item in
            item.filter { !PasteboardReader.imageTypes.contains($0.key) }
                .map { ClipRepresentation(itemIndex: index, type: $0.key, data: $0.value) }
        }
        return NewClip(
            kind: kind, contentHash: hash(isRich ? "rich" : "text", Data(text.utf8)), title: title(of: text),
            text: text,
            representations: representations)
    }

    private static func files(_ files: [ScopedFile]) -> NewClip {
        let urls = files.map(\.url)
        var representations: [ClipRepresentation] = []
        for (index, url) in urls.enumerated() {
            representations.append(
                ClipRepresentation(itemIndex: index, type: fileURLType, data: Data(url.absoluteString.utf8)))
            if let bookmark = try? FileBookmark.create(for: url) {
                representations.append(ClipRepresentation(itemIndex: index, type: bookmarkType, data: bookmark))
            }
        }
        let paths = urls.map { $0.path(percentEncoded: false) }.joined(separator: "\n")
        let title = urls.count == 1 ? urls[0].lastPathComponent : "\(urls.count) files: \(urls[0].lastPathComponent), …"
        let isImage = UTType(filenameExtension: urls[0].pathExtension)?.conforms(to: .image) == true
        return NewClip(
            kind: .file, contentHash: hash("file", Data(paths.utf8)), title: title, text: paths,
            thumbnail: isImage ? ImageTools.thumbnail(of: urls[0], maxPixels: 640) : nil,
            representations: representations)
    }

    private static func title(of text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline).lazy
            .map { $0.trimmingCharacters(in: .whitespaces) }.first { !$0.isEmpty }
        return String((line ?? "").prefix(200))
    }

    private static func hash(_ kind: String, _ data: Data) -> String {
        var hasher = SHA256()
        hasher.update(data: Data(kind.utf8) + [0])
        hasher.update(data: data)
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
