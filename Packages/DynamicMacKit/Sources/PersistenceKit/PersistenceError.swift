import CoreKit

public enum PersistenceError: UserFacingError, Equatable {
    /// The file was written by a newer app version, so opening it could lose data.
    case newerSchema
    case cannotOpen(reason: String)
    case migrationFailed(reason: String)

    public var message: String {
        switch self {
        case .newerSchema: "Your data was saved by a newer version of DynamicMac."
        case .cannotOpen: "DynamicMac could not open its database."
        case .migrationFailed: "DynamicMac could not update its database."
        }
    }

    public var recovery: String {
        switch self {
        case .newerSchema: "Install the latest version. Your data has not been changed."
        case .cannotOpen: "Check that your disk has free space, then reopen the app."
        case .migrationFailed: "Your data has not been changed. A backup is in the data folder."
        }
    }
}
