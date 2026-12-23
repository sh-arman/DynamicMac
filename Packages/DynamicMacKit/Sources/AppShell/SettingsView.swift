import AppKit
import BuiltInDroplets
import DesignSystem
import DropletKit
import SwiftUI

struct SettingsView: View {
    enum Page: String, CaseIterable, Identifiable {
        case general = "General"
        case appearance = "Appearance"
        case shortcuts = "Shortcuts"
        case island = "Island"
        case layout = "Layout"
        case clipboard = "Clipboard"
        case fileTray = "File Tray"
        case capture = "Screenshots"
        case tools = "Timer and Battery"
        case system = "System Monitor"
        case calendar = "Calendar"
        case mail = "Mail"
        case nowPlaying = "Now Playing"
        case music = "Apple Music"
        case spotify = "Spotify"
        case youTube = "YouTube"
        case youTubeMusic = "YouTube Music"
        case safari = "Safari"
        case chrome = "Google Chrome"
        case privacy = "Privacy"
        case storage = "Storage"
        case about = "About"

        static let groups: [(title: String, pages: [Page])] = [
            ("App", [.general, .appearance, .shortcuts]),
            ("Island", [.island, .layout]),
            ("Content", [.clipboard, .fileTray, .capture, .tools, .system]),
            (
                "Integrations",
                [.calendar, .mail, .nowPlaying, .music, .spotify, .youTube, .youTubeMusic, .safari, .chrome]
            ),
            ("Trust", [.privacy, .storage, .about]),
        ]

        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .general: "gearshape.fill"
            case .appearance: "paintbrush.fill"
            case .shortcuts: "command"
            case .island: "capsule.tophalf.filled"
            case .layout: "square.grid.2x2.fill"
            case .clipboard: "doc.on.clipboard.fill"
            case .fileTray: "tray.full.fill"
            case .capture: "text.viewfinder"
            case .tools: "timer"
            case .system: "gauge.with.dots.needle.33percent"
            case .calendar: "calendar"
            case .mail: "envelope.fill"
            case .nowPlaying: "play.fill"
            case .music: "music.note"
            case .spotify: "waveform"
            case .youTube: "play.rectangle.fill"
            case .youTubeMusic: "play.circle.fill"
            case .safari: "safari.fill"
            case .chrome: "globe"
            case .privacy: "hand.raised.fill"
            case .storage: "internaldrive.fill"
            case .about: "info"
            }
        }

        var color: Color {
            switch self {
            case .general, .storage, .about: .gray
            case .appearance, .nowPlaying: .pink
            case .shortcuts: .indigo
            case .island: .black
            case .layout, .tools: .orange
            case .clipboard, .fileTray, .mail, .safari: .blue
            case .capture: .purple
            case .calendar, .music, .youTube, .youTubeMusic: .red
            case .spotify, .chrome: .green
            case .privacy, .system: .teal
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
                            SidebarRow(page: item, isSelected: item == page) {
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
        case .island: IslandPage(island: container.island)
        case .layout: LayoutPage(container: container)
        case .clipboard:
            if let storage = container.storage { ClipboardPage(clipboard: storage.clipboard) } else { unavailable }
        case .fileTray:
            if let storage = container.storage {
                TrayPage(container: container, tray: storage.tray)
            } else {
                unavailable
            }
        case .tools:
            integration(container.tools.timer.info) {
                Section { TimerOptions(droplet: container.tools.timer) }
            }
            integration(container.tools.battery.info) {
                Section { BatteryOptions(droplet: container.tools.battery) }
            }
        case .system:
            let system = container.tools.system
            integration(system.info) {
                Section {
                    LabeledContent("Graphs, disk, network, battery and heat") {
                        Button("Open System Monitor") { container.openSystemMonitor() }
                    }
                }
                SystemOptions(droplet: system)
            }
        case .capture:
            if let storage = container.storage {
                CapturePage(settings: storage.captureSettings, screenshots: storage.screenshots)
            } else {
                unavailable
            }
        case .calendar: integration(calendar.info) { CalendarOptions(droplet: calendar) }
        case .mail: integration(mail.info) { MailOptions(droplet: mail) }
        case .nowPlaying: integration(music.info) { MusicOptions(droplet: music) }
        case .music: integration(music.info) { SourceOptions(droplet: music, source: .music) }
        case .spotify: integration(music.info) { SourceOptions(droplet: music, source: .spotify) }
        case .youTube: integration(music.info) { SiteOptions(droplet: music, site: .youTube) }
        case .youTubeMusic: integration(music.info) { SiteOptions(droplet: music, site: .youTubeMusic) }
        case .safari: integration(music.info) { SourceOptions(droplet: music, source: .safari) }
        case .chrome: integration(music.info) { SourceOptions(droplet: music, source: .chrome) }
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

    /// A service does no work and has no options while its module is not in the island.
    @ViewBuilder private func integration(_ info: DropletInfo, @ViewBuilder options: () -> some View) -> some View {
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
        }
        if isUsed { options() }
    }

    private var unavailable: some View {
        Text(container.problem?.message ?? "Storage is not available.").foregroundStyle(.secondary)
    }
}

private struct SidebarRow: View {
    let page: SettingsView.Page
    let isSelected: Bool
    let select: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: select) {
            HStack(spacing: Spacing.small) {
                SymbolTile(page.symbol, color: page.color)
                Text(page.rawValue)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Spacing.small)
            .padding(.vertical, Spacing.snug)
            .rowSurface(isSelected: isSelected, isHovered: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(page.rawValue)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
