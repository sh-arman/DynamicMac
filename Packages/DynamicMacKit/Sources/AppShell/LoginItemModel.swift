import CoreKit
import Foundation
import Observation
import PlatformKit

@Observable
public final class LoginItemModel {
    public private(set) var status: LoginItemStatus
    public private(set) var didFail = false

    @ObservationIgnored private let service: any LoginItem

    init(service: any LoginItem) {
        self.service = service
        status = service.status
    }

    /// The user can change this in System Settings, so re-read it whenever it is shown.
    func refresh() {
        status = service.status
    }

    func setEnabled(_ isEnabled: Bool) {
        do {
            try service.setEnabled(isEnabled)
            didFail = false
        } catch {
            let error = error as NSError
            Log.platform.error("Login item change failed: \(error.domain, privacy: .public) \(error.code)")
            didFail = true
        }
        refresh()
    }

    func openSystemSettings() {
        service.openSystemSettings()
    }
}
