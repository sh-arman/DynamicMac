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
    private let service: ClipboardService
    private let openHistory: () -> Void

    public init(service: ClipboardService, openHistory: @escaping () -> Void) {
        self.service = service
        self.openHistory = openHistory
    }

    // Saving copies does not depend on this tab, so there is nothing to start.
    public func start() {}
    public func stop() {}

    public func makeView() -> AnyView {
        AnyView(ClipStrip(service: service, openHistory: openHistory))
    }
}

private struct ClipStrip: View {
    let service: ClipboardService
    let openHistory: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            HStack {
                Text("Recent").font(.headline)
                if service.status != .watching { WatchStatus(service: service) }
                Spacer()
                Button("All Clips", systemImage: "magnifyingglass", action: openHistory)
                    .buttonStyle(.borderless)
                    .font(.callout)
            }
            if service.recent.isEmpty {
                EmptyMessage(
                    "No clips yet",
                    detail: service.status == .off
                        ? "Turn on clipboard history in Settings." : "Copy something and it shows up here.",
                    symbol: "doc.on.clipboard")
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: Spacing.small) {
                        ForEach(service.recent.prefix(20)) { ClipCard(clip: $0, service: service) }
                    }
                }
                .scrollIndicators(.never)
            }
        }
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
    let service: ClipboardService
    @State private var isHovered = false

    var body: some View {
        Button {
            Task { await service.use(clip) }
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
            .cardSurface(isHighlighted: isHovered, radius: Radius.widget)
            .rounded(Radius.widget)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .draggable(DraggedClip(clip: clip, store: service.store))
        .contextMenu { ClipMenu(clip: clip, service: service) }
        .accessibilityLabel("\(clip.kind.title): \(clip.title)")
        .accessibilityHint("Copies this clip")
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
