import AppKit
import DesignSystem
import SwiftUI

struct SettingsView: View {
    enum Page: String, CaseIterable, Identifiable {
        case general = "General"
        case appearance = "Appearance"
        case island = "Island"
        case layout = "Layout"
        case integrations = "Integrations"
        case clipboard = "Clipboard"
        case capture = "Screenshots"
        case shortcuts = "Shortcuts"
        case privacy = "Privacy"
        case about = "About"

        var id: String { rawValue }

        var symbol: String {
            switch self {
            case .general: "gearshape.fill"
            case .appearance: "paintbrush.fill"
            case .island: "capsule.tophalf.filled"
            case .layout: "square.grid.2x2.fill"
            case .integrations: "link"
            case .clipboard: "doc.on.clipboard.fill"
            case .capture: "text.viewfinder"
            case .shortcuts: "command"
            case .privacy: "hand.raised.fill"
            case .about: "info"
            }
        }

        var color: Color {
            switch self {
            case .general: .gray
            case .appearance: .pink
            case .island: .black
            case .layout: .orange
            case .integrations: .green
            case .clipboard: .blue
            case .capture: .purple
            case .shortcuts: .indigo
            case .privacy: .teal
            case .about: .gray
            }
        }
    }

    let container: AppContainer
    @State private var page = Page.general

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(Page.allCases) { item in
                    SidebarRow(page: item, isSelected: item == page) { page = item }
                }
                Spacer()
            }
            .padding(10)
            // Leaves room for the window buttons.
            .padding(.top, 36)
            .frame(width: 204)
            .background(.primary.opacity(0.05), in: .rect(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.14))
            }
            .padding(10)
            VStack(alignment: .leading, spacing: 0) {
                Text(page.rawValue)
                    .font(.title.bold())
                    .padding(.horizontal, Spacing.large)
                    .padding(.top, 26)
                    .accessibilityAddTraits(.isHeader)
                Form { content }
                    .formStyle(.grouped)
                    .scrollContentBackground(.hidden)
                    .id(page)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Pane(shape: .rect) }
    }

    @ViewBuilder private var content: some View {
        switch page {
        case .general: GeneralPage(container: container)
        case .appearance: AppearancePage(appearance: container.appearance, island: container.island)
        case .island: IslandPage(island: container.island)
        case .layout: LayoutPage(registry: container.droplets, island: container.island)
        case .integrations: IntegrationsPage(registry: container.droplets, integrations: container.integrations)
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
        case .shortcuts: ShortcutsPage(model: container.shortcuts)
        case .about: AboutPage()
        }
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
            HStack(spacing: 9) {
                Image(systemName: page.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 22, height: 22)
                    .background(page.color.gradient, in: .rect(cornerRadius: 6, style: .continuous))
                    .accessibilityHidden(true)
                Text(page.rawValue)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                isSelected ? AnyShapeStyle(.tint.opacity(0.3)) : AnyShapeStyle(.primary.opacity(isHovered ? 0.07 : 0)),
                in: .rect(cornerRadius: 10, style: .continuous)
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(page.rawValue)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
