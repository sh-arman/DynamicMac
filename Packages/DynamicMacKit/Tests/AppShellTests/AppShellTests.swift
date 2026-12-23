import Foundation
import PersistenceKit
import PlatformKit
import Testing

@testable import AppShell

private nonisolated final class FakeLoginItem: LoginItem {
    struct Refused: Error {}

    let status: LoginItemStatus
    let refuses: Bool

    init(status: LoginItemStatus, refuses: Bool = false) {
        self.status = status
        self.refuses = refuses
    }

    func setEnabled(_ isEnabled: Bool) throws {
        if refuses { throw Refused() }
    }

    func openSystemSettings() {}
}

struct AppShellTests {
    private let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)

    @Test func startsWithAWorkingDatabase() {
        defer { try? FileManager.default.removeItem(at: directory) }
        let container = AppContainer(dataDirectory: directory, loginItem: FakeLoginItem(status: .disabled))
        #expect(container.problem == nil)
    }

    @Test func reportsAnUnusableDataFolderInsteadOfCrashing() throws {
        defer { try? FileManager.default.removeItem(at: directory) }
        try Data().write(to: directory)
        let container = AppContainer(dataDirectory: directory, loginItem: FakeLoginItem(status: .disabled))
        #expect(container.problem != nil)
    }

    @Test func temporaryDataNeverUsesTheRealFolder() {
        let container = AppContainer.live(arguments: [AppContainer.temporaryDataArgument])
        defer { try? FileManager.default.removeItem(at: container.dataDirectory) }
        #expect(container.dataDirectory.path().hasPrefix(URL.temporaryDirectory.path()))
    }

    @Test func refusedLoginItemChangeKeepsTheRealStatus() {
        let model = LoginItemModel(service: FakeLoginItem(status: .disabled, refuses: true))
        model.setEnabled(true)
        #expect(model.didFail)
        #expect(model.status == .disabled)
    }

    @Test func showsWhenMacOSStillNeedsApproval() {
        let model = LoginItemModel(service: FakeLoginItem(status: .needsApproval))
        model.setEnabled(true)
        #expect(!model.didFail)
        #expect(model.status == .needsApproval)
    }
}
