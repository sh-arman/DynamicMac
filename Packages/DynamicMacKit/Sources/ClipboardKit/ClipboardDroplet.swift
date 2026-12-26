import AppKit
import DesignSystem
import DropletKit
import PersistenceKit
import SwiftUI

/// The clipboard tab in the island: recent clips, one click away.
public final class ClipboardDroplet: Droplet {
    public let info = DropletInfo(
        id: "clipboard", name: "Clipboard", symbol: "doc.on.clipboard", summary: "Your recent copies in the island.",
        placement: .page)
    private let model: HistoryModel
    private let openHistory: () -> Void

    /// `close` hides the island, and `openHistory` leads to the page with every clip.
    public init(service: ClipboardService, close: @escaping () -> Void, openHistory: @escaping () -> Void) {
        model = HistoryModel(service: service, place: .island, close: close)
        self.openHistory = openHistory
    }

    /// Call this just before the island opens, to search with the keyboard at once.
    public func prepareSearch() { model.reset(wantsKeyboard: true) }

    // Saving copies does not depend on this tab, so there is nothing to start.
    public func start() {}
    public func stop() {}

    public func makeView() -> AnyView {
        AnyView(ClipStrip(model: model, openHistory: openHistory))
    }
}

private struct ClipStrip: View {
    @Environment(\.takeKeyboard) private var takeKeyboard
    @FocusState private var isSearching: Bool
    @Bindable var model: HistoryModel
    let openHistory: () -> Void

    private var service: ClipboardService { model.service }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            HStack(spacing: Spacing.small) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                // macOS draws its own prompt too high when the field gets the keyboard while the island opens.
                TextField("Search your copies", text: $model.query.text, prompt: Text(verbatim: " "))
                    .textFieldStyle(.plain).focused($isSearching)
                    .overlay(alignment: .leading) {
                        if model.query.text.isEmpty {
                            Text("Search your copies").foregroundStyle(.secondary).allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                    }
                    .font(.headline)
                if service.status != .watching { WatchStatus(service: service) }
                Button("All Clips", systemImage: "macwindow", action: openHistory)
                    .buttonStyle(.borderless)
                    .font(.callout)
            }
            if !model.hasLoaded {
                Color.clear
            } else if model.clips.isEmpty, model.query != ClipQuery() {
                EmptyMessage("Nothing found", detail: "Try other words.", symbol: "magnifyingglass")
            } else if model.clips.isEmpty {
                EmptyMessage(
                    "No clips yet",
                    detail: service.status == .off
                        ? "Turn on clipboard history in Settings." : "Copy something and it shows up here.",
                    symbol: "doc.on.clipboard")
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: Spacing.small) {
                            ForEach(model.clips) { clip in
                                ClipCard(
                                    clip: clip, isSelected: isSearching && clip.id == model.selectedID,
                                    service: service)
                            }
                        }
                    }
                    .scrollIndicators(.never)
                    .onChange(of: model.selectedID) { _, id in
                        if isSearching, let id { proxy.scrollTo(id) }
                    }
                }
            }
        }
        .onKeys(model.handle)
        .task(id: model.request) { await model.load() }
        .onChange(of: model.openCount, initial: true) {
            guard model.wantsKeyboard else { return }
            takeKeyboard()
            isSearching = true
        }
        .onDisappear { model.reset(wantsKeyboard: false) }
    }
}

private struct WatchStatus: View {
    let service: ClipboardService

    var body: some View {
        switch service.status {
        case .paused:
            Button("Paused. Resume", systemImage: "play.fill") { service.resume() }
                .buttonStyle(.borderless)
                .font(.callout)
        case .blocked:
            Button("Save Current Copy", systemImage: "square.and.arrow.down") { service.saveNow() }
                .buttonStyle(.borderless)
                .font(.callout)
        case .off, .watching:
            EmptyView()
        }
    }
}

private struct ClipCard: View {
    let clip: Clip
    let isSelected: Bool
    let service: ClipboardService
    @State private var isHovered = false

    var body: some View {
        Button {
            Task { await service.use(clip, isInSight: true) }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                preview
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .clipped()
                HStack(spacing: Spacing.tiny) {
                    if let source = clip.source { SourceIcon(bundleID: source.bundleID, size: 14) }
                    Text(clip.lastCopiedAt, format: .relative(presentation: .numeric, unitsStyle: .narrow))
                    Spacer(minLength: 0)
                    if clip.isPinned { Image(systemName: "pin.fill") }
                    if clip.isFavorite { Image(systemName: "star.fill") }
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .padding(.horizontal, Spacing.medium)
                .padding(.vertical, Spacing.small)
            }
            .frame(width: 148)
            .frame(maxHeight: .infinity)
            .cardSurface(isHighlighted: isHovered || isSelected, radius: Radius.widget)
            .rounded(Radius.widget)
            .contentShape(.rect)
            .showsCopied(service.copiedID == clip.id)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .draggable(DraggedClip(clip: clip, store: service.store))
        .contextMenu { ClipMenu(clip: clip, service: service) }
        .accessibilityLabel("\(clip.kind.title): \(clip.title)")
        .accessibilityHint("Copies this clip")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder private var preview: some View {
        switch clip.kind {
        case .image, .file:
            ClipThumbnail(clip: clip, service: service) {
                VStack(spacing: Spacing.small) {
                    Image(systemName: clip.kind.symbol).font(.title2).foregroundStyle(clip.kind.tint)
                    Text(clip.title).font(.caption).lineLimit(2).multilineTextAlignment(.center)
                }
                .padding(Spacing.small)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case .color:
            ZStack(alignment: .bottomLeading) {
                ColorValue(clip.excerpt)?.color
                Text(clip.title)
                    .font(.caption.monospaced())
                    .padding(.horizontal, Spacing.snug)
                    .padding(.vertical, Spacing.hair)
                    .background(.black.opacity(0.55), in: .capsule)
                    .padding(Spacing.small)
            }
        default:
            Text(clip.excerpt.trimmingCharacters(in: .whitespacesAndNewlines).prefix(300))
                .font(clip.kind == .code ? .codeExcerpt : .excerpt)
                .foregroundStyle(clip.kind == .url ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .multilineTextAlignment(.leading)
                .padding([.horizontal, .top], Spacing.medium)
        }
    }
}

/// The short confirmation the island shows after a copy.
public struct ClipNotice: View {
    @Environment(\.showsNoticePreview) private var showsPreview
    private let clip: Clip
    private let service: ClipboardService

    public init(clip: Clip, service: ClipboardService) {
        self.clip = clip
        self.service = service
    }

    public var body: some View {
        HStack(spacing: Spacing.medium) {
            if showsPreview {
                ClipIcon(clip: clip, service: service, size: 46)
            } else {
                Image(systemName: kind.symbol).font(.title2).foregroundStyle(kind.tint).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: Spacing.hair) {
                Text(showsPreview ? clip.title : kind.summary()).font(.headline).lineLimit(1)
                Text(caption).font(.callout).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if clip.origin == .screenshot {
                IconButton("Copy", symbol: "doc.on.doc") { Task { await service.copy(clip) } }
            }
            IconButton("Add to favorites", symbol: "star") { Task { await service.setFavorite(true, clip) } }
            IconButton("Delete", symbol: "trash") { Task { await service.delete(clip) } }
        }
    }

    private var kind: NoticeKind { clip.origin == .screenshot ? .screenshot : .copy }

    private var caption: String {
        let kind = clip.origin == .screenshot ? "Screenshot" : clip.kind.title
        return clip.source.map { "\(kind) from \($0.name)" } ?? kind
    }
}
