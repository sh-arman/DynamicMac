import Observation

/// Where the one window of the app is.
@Observable
final class Navigation {
    enum Route: Hashable {
        /// The first start.
        case welcome
        case place(MainView.Place)
        case settings(SettingsView.Page)
    }

    var route = Route.place(.dashboard) {
        didSet {
            if route != oldValue { showsOptions = false }
            if case .settings(let page) = route { settingsPage = page }
        }
    }
    /// Settings open where they were left.
    private(set) var settingsPage = SettingsView.Page.general
    /// Whether the options of a feature are open beside it.
    var showsOptions = false
}
