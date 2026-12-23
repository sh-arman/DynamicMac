import DesignSystem
import DropletKit
import SwiftUI

struct IslandView: View {
    let controller: IslandController

    private var phase: IslandPhase { controller.machine.phase }
    private var layout: IslandLayout { controller.layout }

    private var shape: IslandShape {
        let bottom: CGFloat = phase == .compact ? (layout.usesNotch ? 10 : layout.headerHeight / 2) : 28
        return IslandShape(topRadius: layout.usesNotch ? 0 : bottom, bottomRadius: bottom)
    }

    var body: some View {
        content
            .frame(width: controller.visibleSize.width, height: controller.visibleSize.height, alignment: .top)
            .background { IslandBackdrop(shape: shape, isOpen: phase != .compact, headerHeight: layout.headerHeight) }
            .clipShape(shape)
            .contentShape(shape)
            .shadow(color: .black.opacity(phase == .compact ? 0 : 0.35), radius: 12, y: 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .environment(\.colorScheme, .dark)
            // The standard blue is too dark on this background.
            .tint(Color(red: 0.42, green: 0.71, blue: 1))
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .compact:
            CompactIsland(status: controller.registry.status, notchWidth: layout.notchWidth)
                .contentShape(.rect)
                .onTapGesture { controller.open(page: nil) }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("DynamicMac island")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { controller.open(page: nil) }
                .transition(.opacity)
        case .notice:
            if let notice = controller.notice {
                notice.makeView()
                    .id(notice.id)
                    .padding(.horizontal, Spacing.large)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.top, layout.headerHeight)
                    .transition(.opacity)
            }
        case .expanded:
            ExpandedIsland(controller: controller)
                .transition(.opacity)
        }
    }
}

/// Solid black where it meets the notch, darkened glass below, so white text stays readable on any wallpaper.
private struct IslandBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let shape: IslandShape
    let isOpen: Bool
    let headerHeight: CGFloat

    var body: some View {
        ZStack {
            if isOpen, !reduceTransparency {
                if #available(macOS 26, *) {
                    Color.clear.glassEffect(.regular, in: shape)
                } else {
                    shape.fill(.ultraThinMaterial)
                }
            }
            GeometryReader { proxy in
                let solid = min(headerHeight / max(proxy.size.height, 1), 1)
                let end = isOpen && !reduceTransparency ? 0.5 : 1
                shape.fill(
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: solid * 0.9),
                            .init(color: .black.opacity(max(end, 0.72)), location: min(solid + 0.2, 1)),
                            .init(color: .black.opacity(end), location: 1),
                        ], startPoint: .top, endPoint: .bottom))
            }
            if isOpen {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0), .white.opacity(0.18)], startPoint: .top, endPoint: .bottom))
            }
        }
    }
}

private struct CompactIsland: View {
    let status: CompactStatus?
    let notchWidth: CGFloat

    var body: some View {
        HStack(spacing: 0) {
            if let status {
                Image(systemName: status.symbol)
                    .foregroundStyle(status.tint)
                    .frame(width: IslandLayout.sideWidth, alignment: .leading)
                    .padding(.leading, 14)
                Spacer(minLength: notchWidth)
                Text(status.text)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(width: IslandLayout.sideWidth - 14, alignment: .trailing)
                    .padding(.trailing, 14)
            } else {
                Color.clear
            }
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ExpandedIsland: View {
    let controller: IslandController

    private var pages: [any Droplet] { controller.registry.pages }
    private var selected: (any Droplet)? { pages.first { $0.info.id == controller.page } }

    var body: some View {
        VStack(spacing: 0) {
            header.frame(height: controller.layout.headerHeight)
            Group {
                if let selected {
                    selected.makeView()
                } else {
                    HomePage(widgets: controller.registry.widgets)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(Spacing.medium)
            .overlay {
                if controller.machine.isDragging {
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .strokeBorder(.tint, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                        .padding(Spacing.small)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: 2) {
                IconButton("Home", symbol: "house.fill", isSelected: selected == nil) { controller.page = nil }
                ForEach(pages, id: \.info.id) { droplet in
                    IconButton(
                        droplet.info.name, symbol: droplet.info.symbol, isSelected: selected?.info.id == droplet.info.id
                    ) { controller.page = droplet.info.id }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: controller.layout.notchWidth)
            HStack(spacing: 2) {
                IconButton("Settings", symbol: "gearshape.fill") {
                    controller.close()
                    controller.openSettings()
                }
                IconButton("Close", symbol: "xmark") { controller.close() }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.top, 2)
    }
}

private struct HomePage: View {
    let widgets: [any Droplet]

    var body: some View {
        if widgets.isEmpty {
            EmptyMessage(
                "Nothing here yet", detail: "Turn on Droplets in Settings to see them here.", symbol: "square.grid.2x2")
        } else {
            let columns = Array(
                repeating: GridItem(.flexible(), spacing: Spacing.small), count: min(max(widgets.count, 2), 3))
            ScrollView {
                LazyVGrid(columns: columns, spacing: Spacing.small) {
                    ForEach(widgets, id: \.info.id) { droplet in
                        droplet.makeView()
                            .padding(Spacing.medium)
                            .frame(
                                maxWidth: .infinity, minHeight: IslandLayout.widgetHeight,
                                maxHeight: IslandLayout.widgetHeight, alignment: .topLeading
                            )
                            .cardSurface()
                    }
                }
            }
            .scrollIndicators(.never)
        }
    }
}
