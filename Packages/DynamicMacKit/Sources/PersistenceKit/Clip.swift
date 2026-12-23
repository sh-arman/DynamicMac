import Foundation

public enum ClipKind: String, Sendable, CaseIterable, Codable {
    case text, richText, code, url, image, file, color
}

public enum ClipOrigin: String, Sendable {
    case clipboard, screenshot
}

public struct SourceApp: Sendable, Hashable {
    public let bundleID: String
    public let name: String

    public init(bundleID: String, name: String) {
        self.bundleID = bundleID
        self.name = name
    }
}

/// One saved copy, without its full content.
public struct Clip: Sendable, Identifiable, Hashable {
    public let id: Int64
    public let kind: ClipKind
    public let origin: ClipOrigin
    public let title: String
    /// The first part of the text. Load the representations for all of it.
    public let excerpt: String
    public let ocrText: String
    public let source: SourceApp?
    public let thumbnailHash: String?
    public let lastCopiedAt: Date
    public let copyCount: Int
    public let isFavorite: Bool
    public let isPinned: Bool
}

public struct ClipRepresentation: Sendable, Equatable {
    public let itemIndex: Int
    public let type: String
    public let data: Data

    public init(itemIndex: Int, type: String, data: Data) {
        self.itemIndex = itemIndex
        self.type = type
        self.data = data
    }
}

public struct NewClip: Sendable {
    public var kind: ClipKind
    public var origin: ClipOrigin
    public var contentHash: String
    public var title: String
    public var text: String
    public var source: SourceApp?
    public var thumbnail: Data?
    public var representations: [ClipRepresentation]

    public init(
        kind: ClipKind, origin: ClipOrigin = .clipboard, contentHash: String, title: String, text: String,
        source: SourceApp? = nil, thumbnail: Data? = nil, representations: [ClipRepresentation]
    ) {
        self.kind = kind
        self.origin = origin
        self.contentHash = contentHash
        self.title = title
        self.text = text
        self.source = source
        self.thumbnail = thumbnail
        self.representations = representations
    }
}

public struct ClipCategory: Sendable, Identifiable, Hashable {
    public let id: Int64
    public let name: String
}

public struct ClipQuery: Sendable, Equatable {
    public enum Scope: Sendable, Hashable {
        case all, pinned, favorites, screenshots
        case kind(ClipKind)
        case category(Int64)
    }

    public var text = ""
    public var scope = Scope.all
    public var sourceBundleID: String?
    public var limit = 60

    public init() {}
}
