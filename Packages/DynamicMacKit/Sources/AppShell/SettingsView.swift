import AppKit
import SwiftUI

struct SettingsView: View {
    enum Page: String, CaseIterable, Identifiable {
        case general = "General"
        case island = "Island"
        case clipboard = "Clipboard"
        case privacy = "Privacy"
        case capture = "Screenshots"
        case droplets = "Droplets"
        case shortcuts = "Shortcuts"
        case about = "About"

        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .island: "capsule.tophalf.filled"
            case .clipboard: "doc.on.clipboard"
            case .privacy: "hand.raised"
            case .capture: "text.viewfinder"
            case .droplets: "square.grid.2x2"
            case .shortcuts: "command"
            case .about: "info.circle"
            }
        }
    }

    let container: AppContainer
    @State private var page: Page? = .general

    var body: some View {
        NavigationSplitView {
            List(Page.allCases, selection: $page) { page in
                Label(page.rawValue, systemImage: page.symbol).tag(page)
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 200)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            Form { content }
                .formStyle(.grouped)
                .navigationTitle(page?.rawValue ?? "Settings")
        }
    }

    @ViewBuilder private var content: some View {
        switch page ?? .general {
        case .general: GeneralPage(container: container)
        case .island: IslandPage(island: container.island)
        case .clipboard:
            if let storage = container.storage { ClipboardPage(clipboard: storage.clipboard) } else { unavailable }
        case .privacy:
            if let storage = container.storage {
                PrivacyPage(clipboard: storage.clipboard, dataDirectory: container.dataDirectory)
            } else {
                unavailable
            }
        case .capture:
            if let storage = container.storage {
                CapturePage(settings: storage.captureSettings, screenshots: storage.screenshots)
            } else {
                unavailable
            }
        case .droplets: DropletsPage(registry: container.droplets)
        case .shortcuts: ShortcutsPage(model: container.shortcuts)
        case .about: AboutPage(container: container)
        }
    }

    private var unavailable: some View {
        Text(container.problem?.message ?? "Storage is not available.").foregroundStyle(.secondary)
    }
}
