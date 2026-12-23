import Foundation

extension URL {
    /// The home folder of the user. In the sandbox the usual ways lead to the container instead.
    public static let realHome: URL = {
        guard let home = getpwuid(getuid())?.pointee.pw_dir else { return .homeDirectory }
        return URL(filePath: String(cString: home), directoryHint: .isDirectory)
    }()
}

/// Access to a user's file that survives relaunch. It is read-only, except for the folders of the cleaner.
public enum FileBookmark {
    public static func create(for url: URL, isReadOnly: Bool = true) throws -> Data {
        do {
            return try url.bookmarkData(
                options: isReadOnly ? [.withSecurityScope, .securityScopeAllowOnlyReadAccess] : .withSecurityScope)
        } catch {
            // Unsandboxed processes, such as package tests, cannot always create scoped bookmarks.
            return try url.bookmarkData()
        }
    }

    /// Returns `nil` when the file is gone or access was lost.
    public static func resolve(_ data: Data) -> ScopedFile? {
        var isStale = false
        for options: URL.BookmarkResolutionOptions in [[.withSecurityScope, .withoutUI], .withoutUI] {
            if let url = try? URL(resolvingBookmarkData: data, options: options, bookmarkDataIsStale: &isStale),
                case let file = ScopedFile(url),
                FileManager.default.isReadableFile(atPath: url.path(percentEncoded: false))
            {
                return file
            }
        }
        return nil
    }
}

/// Holds the sandbox open for one file until it is released.
public final class ScopedFile: Sendable {
    public let url: URL
    private let hasScope: Bool

    public init(_ url: URL) {
        self.url = url
        hasScope = url.startAccessingSecurityScopedResource()
    }

    deinit {
        if hasScope { url.stopAccessingSecurityScopedResource() }
    }
}
