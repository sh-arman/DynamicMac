import CoreKit
import Foundation
import Observation
import PersistenceKit
import PlatformKit

/// The composition root: the only place that creates services.
@Observable
public final class AppContainer {
    /// Runs the app on throwaway data, for UI tests.
    public static let temporaryDataArgument = "--temporary-data"

    public let dataDirectory: URL
    public let loginItem: LoginItemModel
    public let database: Result<AppDatabase, PersistenceError>

    public init(dataDirectory: URL, loginItem: any LoginItem) {
        self.dataDirectory = dataDirectory
        self.loginItem = LoginItemModel(service: loginItem)
        do throws(PersistenceError) {
            database = .success(try AppDatabase.open(in: dataDirectory))
        } catch {
            Log.app.error("Database unavailable: \(String(describing: error), privacy: .private)")
            database = .failure(error)
        }
    }

    public static func live(arguments: [String] = ProcessInfo.processInfo.arguments) -> AppContainer {
        let directory =
            arguments.contains(temporaryDataArgument)
            ? URL.temporaryDirectory.appending(path: UUID().uuidString)
            : URL.applicationSupportDirectory.appending(path: "DynamicMac")
        return AppContainer(dataDirectory: directory, loginItem: SystemLoginItem())
    }

    var problem: (any UserFacingError)? {
        if case .failure(let error) = database { error } else { nil }
    }
}
