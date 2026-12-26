import BuiltInDroplets
import CalculatorKit
import Carbon.HIToolbox
import CleanKit
import ClipboardKit
import DesignSystem
import DropletKit
import IslandKit
import NotesKit
import SwiftUI
import TrayKit

/// The one window of the app: a sidebar that stays, and the chosen page beside it.
struct MainView: View {
    enum Place: String, CaseIterable, Identifiable {
        case dashboard = "Dashboard"
        case calendar = "Calendar"
        case mail = "Mail"
        case music = "Music and Video"
        case clipboard = "Clipboard"
        case tray = "File Tray"
        case notes = "Notes"
        case calculator = "Calculator"
        case system = "System Monitor"
        case cleaner = "Cleaner"

        var id: Self { self }

        /// The options that belong to it. They also know its symbol and color.
        var settings: SettingsView.Page? {
            switch self {
            case .dashboard: nil
            case .calendar: .calendar
            case .mail: .mail
            case .music: .music
            case .clipboard: .clipboard
            case .tray: .fileTray
            case .notes: .notes
            case .calculator: .calculator
            case .system: .system
            case .cleaner: .cleaner
            }
        }

        /// How much width the page and its options need side by side.
        var widthWithOptions: CGFloat {
            switch self {
            case .calendar: 1050
            case .mail, .notes, .system: 860
            case .calculator: 760
            case .dashboard, .music, .clipboard, .tray, .cleaner: 0
            }
        }

        var symbol: String { settings?.symbol ?? "square.grid.2x2.fill" }
        var color: Color { settings?.color ?? .indigo }
    }

    let container: AppContainer

    /// macOS puts the keyboard on some button when the window opens. Its frame means something only to those who use Tab.
    @State private var usesTab = false

    private var navigation: Navigation { container.navigation }

    var body: some View {
        Group {
            if navigation.route == .welcome {
                OnboardingView(container: container)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background { Pane(shape: .rect, hasEdge: false) }
            } else {
                HStack(spacing: 0) {
                    Sidebar(container: container).background { Pane(shape: .rect, hasEdge: false) }
                    page
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .focusEffectDisabled(!usesTab)
        .onKeys {
            if Int($0.keyCode) == kVK_Tab { usesTab = true }
            return false
        }
        .disabled(container.palette.isOpen)
        .overlay { if container.palette.isOpen { PaletteView(model: container.palette) } }
        .tracksVisibility()
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: Spacing.medium) {
            header.padding(.horizontal, Spacing.large)
            GeometryReader { area in
                let shown = navigation.showsOptions ? options : nil
                // Where a page would be cut off or squeezed, the options lie over it.
                let isBeside = area.size.width >= widthWithOptions
                PageRouter(container: container).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.trailing, shown != nil && isBeside ? 331 : 0)
                    .overlay(alignment: .trailing) {
                        if let shown {
                            HStack(spacing: 0) {
                                Divider().opacity(0.5)
                                SettingsForm(container: container, page: shown, isBeside: true).frame(width: 330)
                            }
                            .background {
                                if !isBeside { Color(nsColor: .windowBackgroundColor).padding(.top, -Spacing.hair) }
                            }
                        }
                    }
            }
        }
        .padding(.top, Spacing.huge)
        .background { PageBackground() }
    }

    private var header: some View {
        HStack {
            Text(title).font(.pageTitle).accessibilityAddTraits(.isHeader)
            Spacer()
            if options != nil {
                Button(navigation.showsOptions ? "Hide Options" : "Options") { navigation.showsOptions.toggle() }
                    .quietButton()
            }
        }
    }

    private var title: String {
        switch navigation.route {
        case .welcome: ""
        case .place(let place): place.rawValue
        case .settings(let page): page.category.rawValue
        }
    }

    private var widthWithOptions: CGFloat {
        if case .place(let place) = navigation.route { place.widthWithOptions } else { 0 }
    }

    private var options: SettingsView.Page? {
        if case .place(let place) = navigation.route { place.settings } else { nil }
    }
}

private struct Sidebar: View {
    let container: AppContainer

    private var route: Navigation.Route { container.navigation.route }

    var body: some View {
        VStack(spacing: Spacing.hair) {
            ScrollView {
                VStack(spacing: Spacing.hair) {
                    ForEach(MainView.Place.allCases) { place in
                        SidebarRow(
                            title: place.rawValue, symbol: place.symbol, color: place.color,
                            isSelected: route == .place(place)
                        ) { container.openMain(place) }
                        .accessibilityIdentifier("place.\(place.rawValue)")
                    }
                }
            }
            .scrollIndicators(.never)
            SidebarRow(title: "Command Search", symbol: "magnifyingglass", color: .indigo, isSelected: false) {
                container.run(.palette)
            }
            SidebarRow(title: "Settings", symbol: "gearshape.fill", color: .gray, isSelected: isInSettings) {
                container.openSettings()
            }
        }
        .padding(Spacing.small)
        .frame(width: 190)
        .cardSurface(radius: Radius.widget)
        .padding(Spacing.small)
        // Leaves room for the window buttons.
        .padding(.top, Spacing.huge)
    }

    private var isInSettings: Bool { if case .settings = route { true } else { false } }
}

/// Turns a route into its page. Every page shows a service that exists already.
private struct PageRouter: View {
    let container: AppContainer

    var body: some View {
        switch container.navigation.route {
        case .welcome: EmptyView()
        case .settings: SettingsView(container: container)
        case .place(.system): droplet(container.tools.system) { SystemDashboard(droplet: $0) }
        // The system monitor and the settings scroll up to the edge.
        case .place(let place): page(place).padding([.horizontal, .bottom], Spacing.large)
        }
    }

    @ViewBuilder private func page(_ place: MainView.Place) -> some View {
        switch place {
        case .dashboard: DashboardView(container: container)
        case .calendar:
            droplet(container.integrations.calendar) {
                CalendarBoard(droplet: $0)
            }
        case .mail:
            let mail = container.integrations.mail
            if mail.hasMailbox || container.droplets.enabledIDs.contains(mail.info.id) {
                droplet(mail) { MailBoard(droplet: $0) }
            } else {
                MailStart(droplet: mail) { container.droplets.setEnabled(true, mail.info.id) }
                    .cardSurface(radius: Radius.widget)
            }
        case .music:
            droplet(container.integrations.music) {
                MediaBoard(droplet: $0)
            }
        case .clipboard: storage { HistoryView(model: $0.history) }
        case .tray: storage { TrayBoard(service: $0.tray) }
        case .notes:
            storage { storage in
                NotesView(service: storage.notes, isWindow: true).task { await storage.notes.load() }
            }
        case .calculator: CalculatorView(calculator: container.tools.calculator, isWindow: true)
        case .cleaner: CleanView(cleaner: container.tools.cleaner)
        case .system: EmptyView()
        }
    }

    /// A feature that is not in the island does no work, so there is nothing to show.
    @ViewBuilder private func droplet<D: Droplet>(_ droplet: D, @ViewBuilder content: (D) -> some View) -> some View {
        if container.droplets.enabledIDs.contains(droplet.info.id) {
            content(droplet)
        } else {
            VStack(spacing: Spacing.medium) {
                EmptyMessage(
                    "\(droplet.info.name) is turned off",
                    detail: "\(droplet.info.summary) Nothing is read while it is off.",
                    symbol: droplet.info.symbol
                )
                .fixedSize(horizontal: false, vertical: true)
                Button("Turn On") { container.droplets.setEnabled(true, droplet.info.id) }.prominentButton()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .cardSurface(radius: Radius.widget)
        }
    }

    @ViewBuilder private func storage(@ViewBuilder content: (AppContainer.Storage) -> some View) -> some View {
        if let storage = container.storage {
            content(storage)
        } else {
            Text(container.problem?.message ?? "Storage is not available.").foregroundStyle(.secondary)
        }
    }
}

/// The cards of the island, all at once and without its limits.
private struct DashboardView: View {
    let container: AppContainer

    var body: some View {
        if container.droplets.cards.isEmpty {
            EmptyMessage(
                "Nothing to show yet", detail: "Choose your cards in Settings, under Layout.",
                symbol: "square.grid.2x2")
        } else {
            ScrollView {
                CardGrid(registry: container.droplets, rows: IslandMetrics.heights.upperBound, spacing: Spacing.medium)
            }
            .scrollIndicators(.never)
        }
    }
}
