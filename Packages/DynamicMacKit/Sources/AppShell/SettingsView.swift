import AppKit
import BuiltInDroplets
import CleanKit
import DesignSystem
import DropletKit
import SwiftUI

struct SettingsView: View {
    enum Page: String, CaseIterable, Identifiable {
        case general = "General"
        case appearance = "Appearance"
        case shortcuts = "Shortcuts"
        case notices = "Notifications"
        case island = "Island"
        case layout = "Layout"
        case clipboard = "Clipboard"
        case fileTray = "File Tray"
        case notes = "Notes"
        case calculator = "Calculator"
        case capture = "Screenshots"
        case downloads = "Downloads"
        case tools = "Timer and Battery"
        case system = "System Monitor"
        case cleaner = "Cleaner"
        case calendar = "Calendar"
        case mail = "Mail"
        case music = "Music"
        case youTube = "YouTube"
        case privacy = "Privacy"
        case storage = "Storage"
        case about = "About"

        static let groups: [(title: String, pages: [Page])] = [
            ("App", [.general, .appearance, .shortcuts, .notices]),
            ("Island", [.island, .layout]),
            ("Content", [.clipboard, .fileTray, .notes, .calculator, .capture, .downloads, .tools, .system, .cleaner]),
            ("Integrations", [.calendar, .mail, .music, .youTube]),
            ("Trust", [.privacy, .storage, .about]),
        ]

        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .general: "gearshape.fill"
            case .appearance: "paintbrush.fill"
            case .shortcuts: "command"
            case .notices: "bell.badge.fill"
            case .island: "capsule.tophalf.filled"
            case .layout: "square.grid.2x2.fill"
            case .clipboard: "doc.on.clipboard.fill"
            case .fileTray: "tray.full.fill"
            case .notes: "note.text"
            case .calculator: "plus.forwardslash.minus"
            case .capture: "text.viewfinder"
            case .downloads: "arrow.down.circle.fill"
            case .tools: "timer"
            case .system: "gauge.with.dots.needle.33percent"
            case .cleaner: "sparkles"
            case .calendar: "calendar"
            case .mail: "envelope.fill"
            case .music: "music.note"
            case .youTube: "play.rectangle.fill"
            case .privacy: "hand.raised.fill"
            case .storage: "internaldrive.fill"
            case .about: "info"
            }
        }

        var color: Color {
            switch self {
            case .general, .storage, .about: .gray
            case .appearance, .music: .pink
            case .shortcuts: .indigo
            case .island: .black
            case .layout, .tools, .calculator: .orange
            case .notes: .yellow
            case .clipboard, .fileTray, .mail, .downloads: .blue
            case .capture: .purple
            case .calendar, .youTube, .notices: .red
            case .privacy, .system: .teal
            case .cleaner: .green
            }
        }
    }

    let container: AppContainer
    @Environment(\.look) private var look
    @FocusState private var focusedPage: Page?

    private var page: Page { container.settingsPage }

    var body: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.hair) {
                    ForEach(Page.groups, id: \.title) { group in
                        Text(group.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.leading, Spacing.small)
                            .padding(.top, group.title == Page.groups[0].title ? 0 : Spacing.small)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(group.pages) { item in
                            SidebarRow(
                                title: item.rawValue, symbol: item.symbol, color: item.color, isSelected: item == page
                            ) {
                                container.settingsPage = item
                                // The keyboard ring follows the selection instead of staying behind.
                                if focusedPage != nil { focusedPage = item }
                            }
                            .focused($focusedPage, equals: item)
                        }
                    }
                }
                .padding(Spacing.small)
            }
            .scrollIndicators(.never)
            .frame(width: 204)
            .cardSurface(radius: Radius.widget)
            .padding(Spacing.small)
            // Leaves room for the window buttons.
            .padding(.top, Spacing.huge)
            VStack(alignment: .leading, spacing: 0) {
                Text(page.rawValue)
                    .font(.pageTitle)
                    .padding(.horizontal, Spacing.large)
                    .padding(.top, Spacing.huge)
                    .accessibilityAddTraits(.isHeader)
                Divider().padding(.top, Spacing.small)
                Form { content }
                    .formStyle(.grouped)
                    .scrollContentBackground(.hidden)
                    // Rows would otherwise slide up behind the title.
                    .clipped()
                    .id(page)
            }
            // The sidebar stays glass. Text needs a calmer ground.
            .background(Color(nsColor: .windowBackgroundColor).opacity(0.8 * look.window.density))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Pane(shape: .rect) }
    }

    @ViewBuilder private var content: some View {
        let (calendar, mail, music) = (
            container.integrations.calendar, container.integrations.mail, container.integrations.music
        )
        switch page {
        case .general: GeneralPage(container: container)
        case .appearance: AppearancePage(appearance: container.appearance, island: container.island)
        case .shortcuts: ShortcutsPage(model: container.shortcuts)
        case .notices: NoticesPage(container: container)
        case .island: IslandPage(island: container.island)
        case .layout: LayoutPage(container: container)
        case .clipboard:
            if let storage = container.storage {
                ClipboardPage(clipboard: storage.clipboard)
                notification(.copy)
            } else {
                unavailable
            }
        case .fileTray:
            if let storage = container.storage {
                TrayPage(container: container, tray: storage.tray)
            } else {
                unavailable
            }
        case .notes:
            if let storage = container.storage {
                NotesPage(container: container, notes: storage.notes)
            } else {
                unavailable
            }
        case .calculator: CalculatorPage(container: container, calculator: container.tools.calculator)
        case .tools:
            integration(container.tools.timer.info, title: "Timer") {
                TimerOptions(droplet: container.tools.timer)
                notification(.timer)
            }
            integration(container.tools.battery.info, title: "Battery") {
                Section { BatteryOptions(droplet: container.tools.battery) }
                notification(.battery)
            }
        case .system:
            let system = container.tools.system
            integration(system.info) {
                Section {
                    LabeledContent("Graphs, disk, network, battery and heat") {
                        Button("Open System Monitor") { container.openMain(.system) }
                    }
                }
                SystemOptions(droplet: system)
                notification(.system)
            }
        case .cleaner:
            Section {
                LabeledContent("Scan, look through the list and confirm") {
                    Button("Open Cleaner") { container.openMain(.cleaner) }
                }
            }
            CleanOptions(cleaner: container.tools.cleaner)
        case .capture:
            if let storage = container.storage {
                CapturePage(settings: storage.captureSettings, screenshots: storage.screenshots)
                notification(.screenshot)
            } else {
                unavailable
            }
        case .downloads:
            let downloads = container.tools.downloads
            integration(downloads.info) {
                DownloadsOptions(droplet: downloads)
                notification(.download)
            }
        case .calendar:
            integration(calendar.info) {
                CalendarOptions(droplet: calendar)
                notification(.meeting)
            }
        case .mail:
            integration(mail.info) {
                MailOptions(droplet: mail)
                notification(.mail)
            }
        case .music:
            integration(music.info) {
                MusicOptions(droplet: music)
                notification(.song)
            }
        case .youTube: integration(music.info) { YouTubeOptions(droplet: music) }
        case .privacy:
            if let storage = container.storage {
                PrivacyPage(container: container, storage: storage)
            } else {
                unavailable
            }
        case .storage:
            if let storage = container.storage {
                StoragePage(container: container, storage: storage)
            } else {
                unavailable
            }
        case .about: AboutPage()
        }
    }

    private func notification(_ kind: NoticeKind) -> some View {
        Section("Notification") { NoticeRow(kind: kind, container: container) }
    }

    /// A service does no work and has no options while its module is not in the island.
    @ViewBuilder private func integration(
        _ info: DropletInfo, title: String = "", @ViewBuilder options: () -> some View
    ) -> some View {
        let isUsed = container.droplets.enabledIDs.contains(info.id)
        Section {
            Toggle(
                isOn: Binding {
                    isUsed
                } set: {
                    container.droplets.setEnabled($0, info.id)
                }
            ) {
                Text("Show \(info.name) in the island")
                Text(info.summary)
            }
        } header: {
            if !title.isEmpty { Text(title) }
        }
        if isUsed { options() }
    }

    private var unavailable: some View {
        Text(container.problem?.message ?? "Storage is not available.").foregroundStyle(.secondary)
    }
}

struct SidebarRow: View {
    let title: String
    let symbol: String
    let color: Color
    let isSelected: Bool
    let select: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: Spacing.small) {
                SymbolTile(symbol, color: color)
                Text(title)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Spacing.small)
            .padding(.vertical, Spacing.snug)
            .rowSurface(isSelected: isSelected, isHovered: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
