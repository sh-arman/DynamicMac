import Foundation
import Observation
import PersistenceKit

/// What the history window is searching for and which clip is selected.
@Observable
final class HistoryModel {
    struct Request: Equatable {
        let query: ClipQuery
        let revision: Int
    }

    var query = ClipQuery() { didSet { if query != oldValue { shouldSelectFirst = true } } }
    var selectedID: Int64?
    private(set) var clips: [Clip] = []
    private(set) var hasLoaded = false
    /// Changes each time the window opens, so the search field takes the keyboard again.
    private(set) var openCount = 0

    @ObservationIgnored let service: ClipboardService
    @ObservationIgnored let close: () -> Void
    @ObservationIgnored private var shouldSelectFirst = true

    init(service: ClipboardService, close: @escaping () -> Void) {
        self.service = service
        self.close = close
    }

    var request: Request { Request(query: query, revision: service.revision) }
    var selected: Clip? { clips.first { $0.id == selectedID } }

    func reset() {
        if !service.settings.keepsSearch { query = ClipQuery() }
        shouldSelectFirst = true
        selectedID = clips.first?.id
        openCount += 1
    }

    func load() async {
        // Typing quickly cancels this before it searches.
        if !query.text.isEmpty { try? await Task.sleep(for: .milliseconds(50)) }
        guard !Task.isCancelled else { return }
        var query = query
        query.limit = 300
        let result = try? await service.store.clips(query)
        guard !Task.isCancelled else { return }
        hasLoaded = true
        guard let found = result else { return }
        let oldIndex = clips.firstIndex { $0.id == selectedID }
        clips = found
        if shouldSelectFirst {
            selectedID = found.first?.id
            shouldSelectFirst = false
        } else if selected == nil {
            // After a delete, the next clip takes its place.
            selectedID = found.isEmpty ? nil : found[min(oldIndex ?? 0, found.count - 1)].id
        }
    }

    func move(by offset: Int) {
        guard !clips.isEmpty else { return }
        let index = clips.firstIndex { $0.id == selectedID } ?? 0
        selectedID = clips[min(max(index + offset, 0), clips.count - 1)].id
    }

    func use(_ clip: Clip? = nil, plainText: Bool = false) {
        guard let clip = clip ?? selected else { return }
        close()
        Task { await service.use(clip, plainText: plainText) }
    }

    func use(at index: Int) {
        guard clips.indices.contains(index) else { return }
        use(clips[index])
    }

    func perform(_ action: @escaping (ClipboardService, Clip) async -> Void) {
        guard let selected else { return }
        Task { await action(service, selected) }
    }
}
