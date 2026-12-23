import DesignSystem
import DropletKit
import SwiftUI

struct IslandView: View {
    let controller: IslandController

    private var phase: IslandPhase { controller.machine.phase }
    private var layout: IslandLayout { controller.layout }

    private var shape: IslandShape {
        let bottom =
            phase == .compact
            ? (layout.usesNotch ? 10 : layout.headerHeight / 2)
            : controller.appearance.look.radius(Radius.panel)
        return IslandShape(topRadius: layout.usesNotch ? 0 : bottom, bottomRadius: bottom)
    }

    var body: some View {
        content
            .frame(width: controller.visibleSize.width, height: controller.visibleSize.height, alignment: .top)
            .background { IslandBackdrop(shape: shape, isOpen: phase != .compact, headerHeight: layout.headerHeight) }
            .clipShape(shape)
            .contentShape(shape)
            .shadow(
                color: .black.opacity(phase == .compact ? 0 : min(0.35 * controller.appearance.look.shadow, 1)),
                radius: 12, y: 6
            )
            .padding(.top, layout.topInset)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .styled(by: controller.appearance)
    }

    @ViewBuilder private var content: some View {
        switch phase {
        case .compact:
            CompactIsland(status: controller.status, notchWidth: layout.notchWidth)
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
            // Laid out once at its final size. Only the shape around it grows, which keeps opening cheap.
            ExpandedIsland(controller: controller)
                .frame(width: controller.openSize.width, height: controller.openSize.height)
                .animation(nil, value: controller.openSize)
                .transition(.opacity)
        }
    }
}

/// Solid black where it meets the notch, and the user's glass below.
private struct IslandBackdrop: View {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme
    @Environment(\.look) private var look
    let shape: IslandShape
    let isOpen: Bool
    let headerHeight: CGFloat

    var body: some View {
        ZStack {
            if isOpen {
                Pane(shape: shape, fill: look.island)
                // White text needs some darkness behind it, however bright the wallpaper is.
                if scheme == .dark, !reduceTransparency {
                    shape.fill(.black.opacity(look.island.backdrop == .clear ? 0.3 : 0.08))
                }
            }
            GeometryReader { proxy in
                let solid = min(headerHeight / max(proxy.size.height, 1), 1)
                let fade = scheme == .dark ? 0.16 : 0.03
                shape.fill(
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: solid),
                            .init(color: .black.opacity(isOpen ? 0 : 1), location: min(solid + fade, 1)),
                        ], startPoint: .top, endPoint: .bottom))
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
        .font(.compact)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ExpandedIsland: View {
    @Environment(\.look) private var look
    let controller: IslandController

    private var pages: [any Droplet] { controller.registry.pages }
    private var selected: (any Droplet)? { pages.first { $0.info.id == controller.page } }

    var body: some View {
        VStack(spacing: 0) {
            header.frame(height: controller.layout.headerHeight)
            if let notice = controller.urgentNotice {
                notice.makeView()
                    .id(notice.id)
                    .padding(.horizontal, Spacing.medium)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .cardSurface(radius: Radius.widget)
                    .padding([.horizontal, .top], Spacing.medium)
                    .frame(height: IslandLayout.noticeHeight)
            }
            Group {
                if let selected {
                    selected.makeView()
                } else {
                    HomePage(controller: controller)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(Spacing.medium)
            .overlay {
                if controller.machine.state == .dragging {
                    RoundedRectangle(cornerRadius: look.radius(Radius.widget), style: .continuous)
                        .strokeBorder(.tint, style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                        .padding(Spacing.small)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: 0) {
            HStack(spacing: Spacing.hair) {
                IconButton("Home", symbol: "house.fill", isSelected: selected == nil) { controller.select(nil) }
                ForEach(pages, id: \.info.id) { droplet in
                    IconButton(
                        droplet.info.name, symbol: droplet.info.symbol, isSelected: selected?.info.id == droplet.info.id
                    ) { controller.select(droplet.info.id) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: controller.layout.notchWidth)
            HStack(spacing: Spacing.hair) {
                IconButton(
                    controller.isEditing ? "Done" : "Edit Island",
                    symbol: controller.isEditing ? "checkmark" : "slider.horizontal.3", isSelected: controller.isEditing
                ) {
                    if controller.isEditing { controller.finishEditing() } else { controller.edit() }
                }
                IconButton(
                    controller.machine.isPinned ? "Unpin" : "Keep Open",
                    symbol: controller.machine.isPinned ? "pin.fill" : "pin", isSelected: controller.machine.isPinned
                ) { controller.togglePin() }
                IconButton("Settings", symbol: "gearshape.fill") {
                    controller.close()
                    controller.openSettings()
                }
                IconButton("Close", symbol: "xmark") { controller.close() }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 14)
        .padding(.top, Spacing.hair)
        // The header is always black, like the notch.
        .environment(\.colorScheme, .dark)
    }
}

private struct HomePage: View {
    let controller: IslandController

    private var registry: DropletRegistry { controller.registry }

    var body: some View {
        if controller.isEditing {
            ScrollView { LayoutEditor(registry: registry) }.scrollIndicators(.never)
        } else if registry.widgets.isEmpty {
            VStack(spacing: Spacing.small) {
                Text("Home is empty").font(.headline)
                Button("Add Features") { controller.edit() }.quietButton()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                WidgetGrid(spacing: Spacing.small, rowHeight: IslandLayout.widgetHeight) {
                    ForEach(registry.widgets, id: \.info.id) { droplet in
                        droplet.makeView()
                            .padding(Spacing.medium)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .cardSurface(radius: Radius.widget)
                            .layoutValue(key: WidgetGrid.Span.self, value: registry.span(of: droplet))
                    }
                }
            }
            .scrollIndicators(.never)
        }
    }
}
