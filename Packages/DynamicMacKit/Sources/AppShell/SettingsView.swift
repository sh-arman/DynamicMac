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
        case island = "Island"
        case layout = "Layout"
        case clipboard = "Clipboard"
        case fileTray = "File Tray"
        case notes = "Notes"
        case calculator = "Calculator"
        case capture = "Screenshots"
        case downloads = "Downloads"
        case tools = "Timer and Battery"
        case cleaner = "Cleaner"
        case mail = "Mail"
        case calendar = "Calendar"
        case music = "Music and Video"
        case system = "System Monitor"
        case notices = "Notifications"
        case performance = "Performance"
        case permissions = "Permissions"
        case accounts = "Connected Accounts"
        case privacy = "Privacy"
        case storage = "Storage"
        case shortcuts = "Shortcuts"
        case advanced = "Advanced"
        case about = "About"

        /// Where the page is in the list.
        var category: Category { Category.allCases.first { $0.pages.contains(self) } ?? .general }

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
            case .performance: "leaf.fill"
            case .permissions: "checkmark.shield.fill"
            case .accounts: "person.crop.circle.badge.checkmark"
            case .privacy: "hand.raised.fill"
            case .storage: "internaldrive.fill"
            case .advanced: "wrench.and.screwdriver.fill"
            case .about: "info"
            }
        }

        var color: Color {
            switch self {
            case .general, .storage, .advanced, .about: .gray
            case .appearance, .music: .pink
            case .shortcuts: .indigo
            case .island: .black
            case .layout, .tools, .calculator: .orange
            case .notes: .yellow
            case .clipboard, .fileTray, .mail, .downloads, .permissions, .accounts: .blue
            case .capture: .purple
            case .calendar, .notices: .red
            case .privacy, .system: .teal
            case .cleaner, .performance: .green
            }
        }
    }

    /// One line of the list. Some have several pages.
    enum Category: String, CaseIterable, Identifiable {
        case general = "General"
        case appearance = "Appearance"
        case island = "Dynamic Island"
        case modules = "Modules"
        case mail = "Mail Accounts"
        case calendar = "Calendar Accounts"
        case media = "Music and Video"
        case system = "System Monitoring"
        case notices = "Notifications"
        case performance = "Performance"
        case permissions = "Permissions"
        case privacy = "Privacy & Accounts"
        case shortcuts = "Keyboard Shortcuts"
        case advanced = "Advanced"
        case about = "About"

        var id: Self { self }

        var pages: [Page] {
            switch self {
            case .general: [.general]
            case .appearance: [.appearance]
            case .island: [.island, .layout]
            case .modules: [.clipboard, .fileTray, .notes, .calculator, .capture, .downloads, .tools, .cleaner]
            case .mail: [.mail]
            case .calendar: [.calendar]
            case .media: [.music]
            case .system: [.system]
            case .notices: [.notices]
            case .performance: [.performance]
            case .permissions: [.permissions]
            case .privacy: [.accounts, .privacy, .storage]
            case .shortcuts: [.shortcuts]
            case .advanced: [.advanced]
            case .about: [.about]
            }
        }

        var symbol: String { self == .modules ? "square.stack.3d.up.fill" : pages[0].symbol }
    }

    let container: AppContainer
    @FocusState private var focused: Category?

    private var page: Page { container.navigation.settingsPage }

    var body: some View {
        let category = page.category
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Spacing.hair) {
                    ForEach(Category.allCases) { item in
                        SidebarRow(
                            title: item.rawValue, symbol: item.symbol, color: item.pages[0].color,
                            isSelected: item == category
                        ) {
                            container.openSettings(item == category ? page : item.pages[0])
                            // The keyboard ring follows the selection instead of staying behind.
                            if focused != nil { focused = item }
                        }
                        .focused($focused, equals: item)
                        .accessibilityIdentifier("category.\(item.rawValue)")
                    }
                }
                .padding(Spacing.small)
            }
            .scrollIndicators(.never)
            .frame(width: 200)
            Divider().opacity(0.5)
            VStack(alignment: .leading, spacing: 0) {
                if category.pages.count > 1 {
                    FlowRow {
                        ForEach(category.pages) { item in
                            Chip(item.rawValue, symbol: item.symbol, isSelected: item == page) {
                                container.openSettings(item)
                            }
                            .accessibilityIdentifier("settings.\(item.rawValue)")
                        }
                    }
                    .padding(.horizontal, Spacing.large)
                    .padding(.top, Spacing.large)
                }
                SettingsForm(container: container, page: page)
            }
        }
    }
}

/// The options of one page, in the settings or beside the feature itself.
struct SettingsForm: View {
    let container: AppContainer
    let page: SettingsView.Page
    /// Beside the feature, what it shows itself is left out.
    var isBeside = false

    var body: some View {
        Form { content }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            // Rows would otherwise slide up behind the title.
            .clipped()
            .id(page)
    }

    @ViewBuilder private var content: some View {
        let (calendar, mail, music) = (
            container.integrations.calendar, container.integrations.mail, container.integrations.music
        )
        switch page {
        case .general: GeneralPage(container: container)
        case .appearance: AppearancePage(appearance: container.appearance, island: container.island)
        case .shortcuts: ShortcutsPage(model: container.shortcuts)
        case .performance: PerformancePage(container: container)
        case .permissions: PermissionsPage(container: container)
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
                SystemOptions(droplet: system)
                notification(.system)
            }
        case .cleaner:
            CleanOptions(
                cleaner: container.tools.cleaner,
                showsFolders: !isBeside || !container.tools.cleaner.isAtStart)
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
            if !mail.hasMailbox, !container.droplets.enabledIDs.contains(mail.info.id) {
                Section {
                    MailStart(droplet: mail) { container.droplets.setEnabled(true, mail.info.id) }
                        .padding(.vertical, Spacing.large)
                }
            }
        case .music:
            integration(music.info) {
                MusicOptions(droplet: music)
                notification(.song)
            }
        case .accounts:
            ConnectedAccounts(
                calendar: calendar, mail: mail, music: music, isOn: { container.droplets.enabledIDs.contains($0) },
                turnOn: { container.droplets.setEnabled(true, $0) })
        case .advanced: AdvancedPage(container: container)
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
