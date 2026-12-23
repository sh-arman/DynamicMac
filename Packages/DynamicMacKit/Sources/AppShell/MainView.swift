import BuiltInDroplets
import CalculatorKit
import CleanKit
import DesignSystem
import NotesKit
import SwiftUI

/// The features that are too large for the island, in one window.
struct MainView: View {
    enum Place: String, CaseIterable, Identifiable {
        case calendar = "Calendar"
        case notes = "Notes"
        case calculator = "Calculator"
        case system = "System Monitor"
        case cleaner = "Cleaner"

        var id: Self { self }

        /// The settings that belong to it. They also know its symbol and color.
        var settings: SettingsView.Page {
            switch self {
            case .calendar: .calendar
            case .notes: .notes
            case .calculator: .calculator
            case .system: .system
            case .cleaner: .cleaner
            }
        }
    }

    let container: AppContainer

    private var place: Place { container.place }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: Spacing.hair) {
                ForEach(Place.allCases) { item in
                    SidebarRow(
                        title: item.rawValue, symbol: item.settings.symbol, color: item.settings.color,
                        isSelected: item == place
                    ) { container.place = item }
                }
                Spacer()
                if container.storage != nil {
                    SidebarRow(title: "Clipboard", symbol: "doc.on.clipboard.fill", color: .blue, isSelected: false) {
                        container.run(.history)
                    }
                }
                SidebarRow(title: "Command Search", symbol: "magnifyingglass", color: .indigo, isSelected: false) {
                    container.run(.palette)
                }
                SidebarRow(title: "Settings", symbol: "gearshape.fill", color: .gray, isSelected: false) {
                    container.openSettings()
                }
            }
            .padding(Spacing.small)
            .frame(width: 190)
            .cardSurface(radius: Radius.widget)
            .padding(Spacing.small)
            // Leaves room for the window buttons.
            .padding(.top, Spacing.huge)
            VStack(alignment: .leading, spacing: Spacing.medium) {
                HStack {
                    Text(place.rawValue).font(.pageTitle).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Options…") { container.openSettings(place.settings) }.quietButton()
                }
                .padding(.horizontal, place == .system ? Spacing.large : 0)
                content.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.top, Spacing.huge)
            // The system monitor scrolls up to the edge.
            .padding([.horizontal, .bottom], place == .system ? 0 : Spacing.large)
            .background(Color(nsColor: .windowBackgroundColor).opacity(0.5))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Pane(shape: .rect) }
    }

    @ViewBuilder private var content: some View {
        switch place {
        case .calendar:
            let calendar = container.integrations.calendar
            if isUsed(calendar.info.id) {
                CalendarBoard(droplet: calendar)
            } else {
                unused("Calendar", calendar.info.id)
            }
        case .notes:
            if let notes = container.storage?.notes {
                NotesView(service: notes, isWindow: true).task { await notes.load() }
            } else {
                Text(container.problem?.message ?? "Storage is not available.").foregroundStyle(.secondary)
            }
        case .calculator: CalculatorView(calculator: container.tools.calculator, isWindow: true)
        case .cleaner: CleanView(cleaner: container.tools.cleaner)
        case .system:
            let system = container.tools.system
            if isUsed(system.info.id) { SystemDashboard(droplet: system) } else { unused("System", system.info.id) }
        }
    }

    private func isUsed(_ id: String) -> Bool { container.droplets.enabledIDs.contains(id) }

    /// These two read from the Mac, and a feature that is not in the island does no work.
    private func unused(_ name: String, _ id: String) -> some View {
        Prompt("The \(name) card is not in the island, so nothing is read.", symbol: place.settings.symbol) {
            Button("Add It") { container.droplets.setEnabled(true, id) }
        }
        .frame(maxWidth: 380)
    }
}
