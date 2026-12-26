import AppKit
import Carbon.HIToolbox
import Observation
import PersistenceKit

/// What the history is searching for and which clip is selected.
@Observable
public final class HistoryModel {
    /// The island works for the app in front. The page of the main window shows more, and only copies.
    enum Place { case island, window }

    struct Request: Equatable {
        let query: ClipQuery
        let revision: Int
    }

    var query = ClipQuery() { didSet { if query != oldValue { shouldSelectFirst = true } } }
    var selectedID: Int64?
    private(set) var clips: [Clip] = []
    private(set) var hasLoaded = false
    /// Changes each time the history opens, so the search field takes the keyboard again.
    private(set) var openCount = 0
    @ObservationIgnored private(set) var wantsKeyboard = false

    @ObservationIgnored let service: ClipboardService
    @ObservationIgnored let place: Place
    @ObservationIgnored private let close: () -> Void
    @ObservationIgnored private var shouldSelectFirst = true

    /// The history as a page of the main window.
    public convenience init(service: ClipboardService) { self.init(service: service, place: .window) }

    init(service: ClipboardService, place: Place, close: @escaping () -> Void = {}) {
        self.service = service
        self.place = place
        self.close = close
    }

    var request: Request { Request(query: query, revision: service.revision) }
    var selected: Clip? { clips.first { $0.id == selectedID } }

    func reset(wantsKeyboard: Bool) {
        self.wantsKeyboard = wantsKeyboard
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
        query.limit = place == .window ? 300 : 40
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
        Task { await service.use(clip, plainText: plainText, isInSight: place == .window) }
    }

    /// Returns `true` when the key was used here and must not reach the search field.
    func handle(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        switch (Int(event.keyCode), modifiers) {
        case (kVK_Escape, []):
            if !query.text.isEmpty {
                query.text = ""
            } else if place == .island {
                close()
            } else {
                return false
            }
        case (kVK_DownArrow, []): move(by: 1)
        case (kVK_UpArrow, []): move(by: -1)
        // In the island the clips are side by side.
        case (kVK_RightArrow, []) where place == .island: move(by: 1)
        case (kVK_LeftArrow, []) where place == .island: move(by: -1)
        case (kVK_PageDown, []): move(by: 8)
        case (kVK_PageUp, []): move(by: -8)
        case (kVK_Return, []), (kVK_ANSI_KeypadEnter, []): use()
        case (kVK_Return, .shift): use(plainText: true)
        case (kVK_Delete, .command): perform { await $0.delete($1) }
        case (_, .command):
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "c":
                // Selected text in the preview copies as usual.
                if let text = event.window?.firstResponder as? NSTextView, text.selectedRange().length > 0 {
                    return false
                }
                use()
            case "p": perform { await $0.setPinned(!$1.isPinned, $1) }
            case "d": perform { await $0.setFavorite(!$1.isFavorite, $1) }
            case "o": perform { await $0.open($1) }
            case let digit? where Int(digit).map((1...9).contains) == true: use(at: (Int(digit) ?? 1) - 1)
            default: return false
            }
        default: return false
        }
        return true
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
