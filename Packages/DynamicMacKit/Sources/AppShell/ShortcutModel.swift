import Carbon.HIToolbox
import Foundation
import Observation
import PlatformKit

enum AppCommand: String, CaseIterable, Identifiable {
    case palette, history, island, window, newNote, screenshot, screenText, pause

    var id: String { rawValue }

    var title: String {
        switch self {
        case .palette: "Command search"
        case .history: "Clipboard history"
        case .window: "Open the main window"
        case .newNote: "New note"
        case .island: "Open the island"
        case .screenshot: "Take a screenshot"
        case .screenText: "Copy text from the screen"
        case .pause: "Pause or resume the clipboard"
        }
    }

    var defaultShortcut: Shortcut? {
        switch self {
        case .palette: Shortcut(keyCode: kVK_ANSI_K, modifiers: controlKey | optionKey)
        case .history: Shortcut(keyCode: kVK_ANSI_V, modifiers: cmdKey | shiftKey)
        case .island: Shortcut(keyCode: kVK_ANSI_I, modifiers: controlKey | optionKey)
        case .screenText: Shortcut(keyCode: kVK_ANSI_T, modifiers: controlKey | optionKey)
        case .window, .newNote, .screenshot, .pause: nil
        }
    }
}

/// The global shortcuts the user picked.
@Observable
final class ShortcutModel {
    private(set) var shortcuts: [AppCommand: Shortcut] = [:]
    /// Commands whose shortcut another app or macOS already uses.
    private(set) var conflicts: Set<AppCommand> = []

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let center = HotkeyCenter()
    @ObservationIgnored private var action: ((AppCommand) -> Void)?

    init(defaults: UserDefaults) {
        self.defaults = defaults
        for command in AppCommand.allCases {
            // Empty data means the user removed the shortcut.
            if let data = defaults.data(forKey: Self.key(command)) {
                shortcuts[command] = try? JSONDecoder().decode(Shortcut.self, from: data)
            } else {
                shortcuts[command] = command.defaultShortcut
            }
        }
    }

    func start(action: @escaping (AppCommand) -> Void) {
        self.action = action
        for command in AppCommand.allCases { register(command) }
    }

    func set(_ shortcut: Shortcut?, for command: AppCommand) {
        if let shortcut {
            for other in AppCommand.allCases where other != command && shortcuts[other] == shortcut {
                set(nil, for: other)
            }
        }
        shortcuts[command] = shortcut
        defaults.set(shortcut.flatMap { try? JSONEncoder().encode($0) } ?? Data(), forKey: Self.key(command))
        register(command)
    }

    func reset() {
        for command in AppCommand.allCases {
            defaults.removeObject(forKey: Self.key(command))
            shortcuts[command] = command.defaultShortcut
        }
        resume()
    }

    /// Lets the user press a combination this app already uses while recording a new one.
    func suspend() {
        for command in AppCommand.allCases { center.set(nil, for: command.rawValue) {} }
    }

    func resume() {
        for command in AppCommand.allCases { register(command) }
    }

    private func register(_ command: AppCommand) {
        guard let action else { return }
        if center.set(shortcuts[command], for: command.rawValue, action: { action(command) }) {
            conflicts.remove(command)
        } else {
            conflicts.insert(command)
        }
    }

    private static func key(_ command: AppCommand) -> String { "shortcut.\(command.rawValue)" }
}
