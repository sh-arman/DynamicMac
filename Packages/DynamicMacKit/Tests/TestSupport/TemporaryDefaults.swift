import Foundation

extension UserDefaults {
    private static let prefix = "DynamicMacTests.\(ProcessInfo.processInfo.processIdentifier)."

    /// macOS writes a file into the Library of the user for each of these, so they go when the tests end.
    private static let cleaning: Void = {
        atexit { UserDefaults.removeTemporary() }
    }()

    /// Empty settings of their own for one test.
    public static func temporary() -> UserDefaults {
        _ = cleaning
        return UserDefaults(suiteName: prefix + UUID().uuidString)!
    }

    private static func removeTemporary() {
        let folder = URL.libraryDirectory.appending(path: "Preferences")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        for name in names where name.hasPrefix(prefix) {
            UserDefaults.standard.removePersistentDomain(forName: String(name.dropLast(".plist".count)))
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
    }
}
