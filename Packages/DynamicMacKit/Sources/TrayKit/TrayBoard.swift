import DesignSystem
import Quartz
import SwiftUI

/// The tray as a page of the main window, with room for a large preview.
public struct TrayBoard: View {
    private let service: TrayService
    @State private var isTargeted = false
    @State private var isPicking = false

    public init(service: TrayService) { self.service = service }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.small) {
            HStack(spacing: Spacing.small) {
                TrayHeader(service: service, isPage: true)
                Button("Add Files…") { isPicking = true }.quietButton()
            }
            HStack(spacing: Spacing.medium) {
                files
                if let item = service.previewed, let url = item.url { preview(item, url) }
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            service.accept(urls.filter(\.isFileURL))
        } isTargeted: {
            isTargeted = $0
        }
        .fileImporter(isPresented: $isPicking, allowedContentTypes: [.item], allowsMultipleSelection: true) {
            if case .success(let urls) = $0 { _ = service.accept(urls) }
        }
        .task { await service.reload() }
        .onDisappear { service.previewed = nil }
    }

    private var files: some View {
        Group {
            if service.items.isEmpty {
                EmptyMessage(
                    "Drop files here", detail: "They stay here until you drag them where you need them.",
                    symbol: "arrow.down.doc")
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 118), spacing: Spacing.small)]) {
                        ForEach(service.items) { item in
                            TrayTile(item: item, service: service) { service.previewed = $0 }.frame(height: 152)
                        }
                    }
                    .padding(Spacing.medium)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .cardSurface(isHighlighted: isTargeted, radius: Radius.widget)
    }

    private func preview(_ item: TrayItem, _ url: URL) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(item.record.name).font(.cardTitle).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: Spacing.small)
                Button("Open") { service.open(item) }.quietButton()
                IconButton("Close Preview", symbol: "xmark") { service.previewed = nil }
            }
            .padding(Spacing.medium)
            FilePreview(url: url)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .cardSurface(radius: Radius.widget)
        .rounded(Radius.widget)
        .onKeys { event in
            guard event.charactersIgnoringModifiers == " " || event.charactersIgnoringModifiers == "\u{1B}" else {
                return false
            }
            service.previewed = nil
            return true
        }
    }
}

/// Quick Look.
private struct FilePreview: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> QLPreviewView {
        let view = QLPreviewView(frame: .zero, style: .normal) ?? QLPreviewView()
        view.shouldCloseWithWindow = false
        return view
    }

    func updateNSView(_ view: QLPreviewView, context: Context) {
        if view.previewItem?.previewItemURL != url { view.previewItem = url as NSURL }
    }

    static func dismantleNSView(_ view: QLPreviewView, coordinator: ()) { view.close() }
}
