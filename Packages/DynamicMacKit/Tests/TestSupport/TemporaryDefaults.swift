import Foundation

extension UserDefaults {
    private static let prefix = "DynamicMacTests."

    /// macOS writes a file into the Library of the user for each of these, but only after the tests have ended. So every
    /// run removes those of the runs before.
    private static let cleaning: Void = {
        let folder = URL.libraryDirectory.appending(path: "Preferences")
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
        for name in names where name.hasPrefix(prefix) {
            // The tests of other modules may run at the same time.
            guard let process = pid_t(name.split(separator: ".")[1]), kill(process, 0) != 0 else { continue }
            try? FileManager.default.removeItem(at: folder.appending(path: name))
        }
    }()

    /// Empty settings of their own for one test.
    public static func temporary() -> UserDefaults {
        _ = cleaning
        return UserDefaults(suiteName: "\(prefix)\(ProcessInfo.processInfo.processIdentifier).\(UUID().uuidString)")!
    }
}
