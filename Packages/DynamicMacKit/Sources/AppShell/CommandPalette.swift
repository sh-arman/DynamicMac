import AppKit
import Carbon.HIToolbox
import DesignSystem
import Observation
import SwiftUI

/// Something the command search can do.
struct Command: Identifiable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    var color = Color.gray
    /// Other words people may look for.
    var words = ""
    let run: () -> Void

    /// How well it fits. `nil` if a word is missing, and a lower number is better.
    static func rank(_ query: String, title: String, words: String) -> Int? {
        func parts(_ text: String) -> [String] {
            text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                .split { !$0.isLetter && !$0.isNumber }.map(String.init)
        }
        let (wanted, titles, others) = (parts(query), parts(title), parts(words))
        guard wanted.allSatisfy({ part in (titles + others).contains { $0.hasPrefix(part) } }) else { return nil }
        if titles.starts(with: wanted, by: { $0.hasPrefix($1) }) { return 0 }
        if let first = wanted.first, let last = wanted.last, titles.first?.hasPrefix(first) == true,
            titles.contains(where: { $0.hasPrefix(last) })
        {
            return 1
        }
        return wanted.allSatisfy { part in titles.contains { $0.hasPrefix(part) } } ? 2 : 3
    }
}

@Observable
final class PaletteModel {
    var query = "" { didSet { if query != oldValue { selection = 0 } } }
    private(set) var selection = 0
    /// Changes each time the panel opens, so that the field takes the keyboard again.
    private(set) var openCount = 0
    private(set) var commands: [Command] = []
    @ObservationIgnored private let search: (String) -> [Command]
    @ObservationIgnored private let close: () -> Void

    /// `search` adds what depends on the text, such as the result of a formula.
    init(search: @escaping (String) -> [Command], close: @escaping () -> Void) {
        self.search = search
        self.close = close
    }

    func open(_ commands: [Command]) {
        self.commands = commands
        (query, selection) = ("", 0)
        openCount += 1
    }

    var found: [Command] {
        guard !query.allSatisfy(\.isWhitespace) else { return commands }
        let fitting = commands.enumerated().compactMap { index, command in
            Command.rank(query, title: command.title, words: "\(command.words) \(command.detail)").map {
                (rank: $0, index: index, command: command)
            }
        }
        return search(query) + fitting.sorted { ($0.rank, $0.index) < ($1.rank, $1.index) }.map(\.command)
    }

    func move(by step: Int) {
        let count = found.count
        if count > 0 { selection = min(max(selection + step, 0), count - 1) }
    }

    func run(_ command: Command? = nil) {
        let found = found
        guard let command = command ?? (found.indices.contains(selection) ? found[selection] : nil) else { return }
        // The command may open a window, which has to come in front.
        close()
        command.run()
    }
}

/// Finds every page and action from the keyboard.
final class CommandPalette {
    private static let size = CGSize(width: 620, height: 420)
    private static let margin: CGFloat = 40

    private let panel = KeyPanel("Command Search")
    private let model: PaletteModel
    private weak var container: AppContainer?

    init(container: AppContainer) {
        self.container = container
        let panel = panel
        model = PaletteModel { [weak container] in
            container?.answers(to: $0) ?? []
        } close: { [weak panel] in
            panel?.orderOut(nil)
        }
        let host = NSHostingView(
            rootView: PaletteView(model: model).frame(width: Self.size.width, height: Self.size.height)
                .padding(Self.margin)
                .styled(by: container.appearance))
        host.sizingOptions = []
        panel.contentView = host
        panel.onKeyDown = { [weak self] in self?.handle($0) ?? false }
    }

    func toggle() {
        guard !panel.isVisible else { return panel.orderOut(nil) }
        guard let container, panel.place(Self.size, margin: Self.margin) else { return }
        // Without its tab in the island nothing has read the notes yet.
        Task { await container.storage?.notes.load() }
        model.open(container.commands)
        panel.makeKeyAndOrderFront(nil)
    }

    private func handle(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        switch (Int(event.keyCode), modifiers) {
        case (kVK_Escape, []): if model.query.isEmpty { panel.orderOut(nil) } else { model.query = "" }
        case (kVK_DownArrow, []): model.move(by: 1)
        case (kVK_UpArrow, []): model.move(by: -1)
        case (kVK_PageDown, []): model.move(by: 7)
        case (kVK_PageUp, []): model.move(by: -7)
        case (kVK_Return, []), (kVK_ANSI_KeypadEnter, []): model.run()
        case (kVK_ANSI_W, .command): panel.orderOut(nil)
        default: return false
        }
        return true
    }
}

private struct PaletteView: View {
    @Bindable var model: PaletteModel
    @FocusState private var isSearching: Bool

    var body: some View {
        let found = model.found
        VStack(spacing: 0) {
            HStack(spacing: Spacing.medium) {
                Image(systemName: "magnifyingglass").font(.title3).foregroundStyle(.secondary).accessibilityHidden(true)
                TextField("Find a page, an action or a note, or work something out", text: $model.query)
                    .textFieldStyle(.plain).font(.title3).focused($isSearching)
            }
            .padding(.horizontal, Spacing.large)
            .padding(.vertical, 18)
            Divider().opacity(0.5)
            Group {
                if found.isEmpty {
                    EmptyMessage("Nothing found", detail: "Try other words.", symbol: "magnifyingglass")
                } else {
                    list(found)
                }
            }
            .background(Color(nsColor: .textBackgroundColor).opacity(0.4))
            Divider().opacity(0.5)
            HStack(spacing: Spacing.medium) {
                KeyHint("↑↓", "Choose")
                KeyHint("↩", "Open")
                KeyHint("⎋", "Close")
                Spacer()
            }
            .padding(.horizontal, Spacing.large)
            .padding(.vertical, Spacing.small)
        }
        .floatingSurface()
        .onChange(of: model.openCount, initial: true) { isSearching = true }
    }

    private func list(_ found: [Command]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: Spacing.hair) {
                    ForEach(Array(found.enumerated()), id: \.element.id) { index, command in
                        CommandRow(command: command, isSelected: index == model.selection) { model.run(command) }
                            .id(command.id)
                    }
                }
                .padding(Spacing.small)
            }
            .onChange(of: model.selection) { _, index in
                if found.indices.contains(index) { proxy.scrollTo(found[index].id) }
            }
        }
    }
}

private struct CommandRow: View {
    let command: Command
    let isSelected: Bool
    let run: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: run) {
            HStack(spacing: Spacing.small) {
                SymbolTile(command.symbol, color: command.color)
                Text(command.title).font(.control).lineLimit(1)
                Spacer(minLength: Spacing.small)
                Text(command.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(.horizontal, Spacing.small)
            .padding(.vertical, Spacing.snug)
            .rowSurface(isSelected: isSelected, isHovered: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(command.title)
        .accessibilityHint(command.detail)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension AppContainer {
    /// Everything the app can do now, the most used first.
    var commands: [Command] {
        func action(
            _ title: String, _ symbol: String, _ color: Color, detail: String = "", words: String = "",
            run: @escaping () -> Void
        ) -> Command {
            Command(id: title, title: title, detail: detail, symbol: symbol, color: color, words: words, run: run)
        }
        func shortcut(_ command: AppCommand) -> String { shortcuts.shortcuts[command]?.label ?? "" }

        var list = MainView.Place.allCases.map { place in
            action("Open \(place.rawValue)", place.settings.symbol, place.settings.color) { self.openMain(place) }
        }
        list.append(
            action("Open Island", "capsule.tophalf.filled", .black, detail: shortcut(.island)) { self.run(.island) })
        if storage != nil {
            list += [
                action(
                    "Clipboard History", "doc.on.clipboard.fill", .blue, detail: shortcut(.history),
                    words: "paste clips"
                ) {
                    self.run(.history)
                },
                action("New Note", "square.and.pencil", .yellow, detail: shortcut(.newNote), words: "write") {
                    self.writeNote()
                },
                action("New Note from Copied Text", "doc.on.clipboard", .yellow, words: "clipboard paste") {
                    self.writeNoteFromCopy()
                },
            ]
        }
        if integrations.calendar.canWrite {
            list.append(
                action("New Event", "calendar.badge.plus", .red, words: "calendar meeting add") { self.addEvent() })
        }
        if droplets.enabledIDs.contains(tools.timer.info.id) {
            for minutes in tools.timer.minutes {
                list.append(
                    action("Start a \(minutes) Minute Timer", "timer", .orange, words: "countdown") {
                        self.tools.timer.begin(minutes: minutes)
                    })
            }
            list.append(
                action("Start Focus Session", "timer", .orange, words: "pomodoro break") {
                    self.tools.timer.beginFocus()
                })
            if tools.timer.isActive {
                list.append(action("Stop the Timer", "stop.fill", .orange) { self.tools.timer.stop() })
            }
        }
        list.append(
            action(
                "Copy Text from Screen", "text.viewfinder", .purple, detail: shortcut(.screenText), words: "ocr read"
            ) {
                self.run(.screenText)
            })
        if let clipboard = storage?.clipboard, [.watching, .paused].contains(clipboard.status) {
            let isPaused = clipboard.status == .paused
            list.append(
                action(
                    isPaused ? "Resume Clipboard History" : "Pause Clipboard History",
                    isPaused ? "play.fill" : "pause.fill",
                    .blue, detail: shortcut(.pause), words: "private"
                ) { self.run(.pause) })
        }
        list += SettingsView.Page.allCases.map { page in
            action("\(page.rawValue) Settings", page.symbol, page.color, detail: "Settings", words: page.words) {
                self.openSettings(page)
            }
        }
        list.append(action("Quit DynamicMac", "power", .gray) { NSApp.terminate(nil) })
        return list
    }

    /// The result of a formula, and notes with these words.
    func answers(to query: String) -> [Command] {
        var list: [Command] = []
        let calculator = tools.calculator
        if let result = calculator.result(of: query) {
            list.append(
                Command(
                    id: "result", title: "= \(result.shown)", detail: "Copy the result", symbol: "equal", color: .orange
                ) { calculator.copyText(result.plain) })
        }
        guard let notes = storage?.notes, query.count > 1 else { return list }
        return list
            + notes.search(query).prefix(4).map { note in
                Command(
                    id: note.id.uuidString, title: note.title, detail: "Note", symbol: "note.text", color: .yellow
                ) {
                    notes.select(note)
                    self.openMain(.notes)
                }
            }
    }
}

extension SettingsView.Page {
    /// Other words for what is on the page.
    fileprivate var words: String {
        switch self {
        case .general: "login start dock menu bar icon reset"
        case .appearance: "dark light glass color background theme"
        case .shortcuts: "keyboard keys hotkey"
        case .notices: "notices quiet hours sound silent bell do not disturb"
        case .downloads: "browser files folder progress"
        case .island: "notch hover position size display"
        case .layout: "cards widgets arrange presets drag"
        case .clipboard: "history copy ignore apps private"
        case .fileTray: "files drop"
        case .notes: "folders size order"
        case .calculator: "math history degrees"
        case .capture: "text recognition ocr folder"
        case .tools: "timer battery sound"
        case .system: "processor memory disk network"
        case .cleaner: "clean caches logs trash space junk large files"
        case .calendar: "events google outlook reminders meetings"
        case .mail: "gmail outlook unread"
        case .music: "spotify player songs"
        case .youTube: "chrome safari browser video"
        case .privacy: "permissions internet data"
        case .storage: "delete data space"
        case .about: "version creator website license"
        }
    }
}
