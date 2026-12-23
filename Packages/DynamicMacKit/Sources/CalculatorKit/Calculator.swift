import AppKit
import CoreKit
import Observation

public typealias CalculatorSettings = PreferenceStore<CalculatorPreferences>

public nonisolated struct Calculation: Codable, Hashable, Identifiable, Sendable {
    public let id: UUID
    let formula: String
    let result: Double
}

public nonisolated struct CalculatorPreferences: Preferences {
    public var isScientific = true
    public var usesDegrees = true
    public var keepsHistory = true
    var history: [Calculation] = []

    public init() {}

    public enum CodingKeys: String, CodingKey, CaseIterable {
        case isScientific = "calculatorScientific"
        case usesDegrees = "calculatorDegrees"
        case keepsHistory = "calculatorKeepsHistory"
        case history = "calculatorHistory"
    }
}

/// What is being worked out, in the island and in the window at the same time.
@Observable
public final class Calculator {
    static let historyLimit = 50

    public let settings: CalculatorSettings
    /// The formula. Every change can be undone.
    var text = "" {
        didSet {
            guard text != oldValue else { return }
            problem = nil
            guard !isUndoing else { return }
            undoSteps = (undoSteps + [oldValue]).suffix(200)
        }
    }
    private(set) var problem: Formula.Problem?
    /// Newest first. Without a saved history it lasts until the app quits.
    private(set) var history: [Calculation]
    private(set) var undoSteps: [String] = []
    /// The text is a result, so the next digit starts over and the next operator goes on with it.
    private(set) var isResult = false
    @ObservationIgnored private var isUndoing = false
    @ObservationIgnored private let pasteboard: NSPasteboard

    public init(defaults: UserDefaults, pasteboard: NSPasteboard) {
        settings = CalculatorSettings(defaults: defaults)
        self.pasteboard = pasteboard
        history = settings.history
    }

    public var hasHistory: Bool { !history.isEmpty }

    /// The result so far, while there is something to work out.
    var preview: Double? { Formula.isWorthSolving(text) ? try? solve(text) : nil }

    /// Works out a formula that was typed somewhere else, such as in the command search.
    public func result(of text: String) -> (shown: String, plain: String)? {
        guard Formula.isWorthSolving(text) else { return nil }
        return (try? solve(text)).map { (Self.format($0), Self.plain($0)) }
    }

    private func solve(_ text: String) throws(Formula.Problem) -> Double {
        try Formula.solve(text, last: history.first?.result ?? 0, usesDegrees: settings.usesDegrees)
    }

    // MARK: Keys

    func press(_ key: String) {
        let startsOver = isResult && !(key.first.map { "+−×÷^!%".contains($0) } ?? false)
        text = startsOver ? key : text + key
        isResult = false
    }

    /// What the text field reports after each key on the keyboard.
    func typed(_ new: String) {
        guard new != text else { return }
        if isResult, new.count == text.count + 1, new.hasPrefix(text), let key = new.last {
            press(String(key))
        } else {
            text = String(new.prefix(Formula.longest))
            isResult = false
        }
    }

    func deleteLast() {
        // "sin(" goes away in one step, as it came.
        let name = Formula.functions.map { $0 + "(" }.filter(text.hasSuffix).max { $0.count < $1.count }
        text.removeLast(min(name?.count ?? 1, text.count))
        isResult = false
    }

    func clear() {
        text = ""
        isResult = false
    }

    func undo() {
        guard let last = undoSteps.popLast() else { return }
        isUndoing = true
        text = last
        isUndoing = false
        isResult = false
    }

    func equals() {
        guard !text.allSatisfy(\.isWhitespace), !isResult else { return }
        do {
            let result = try solve(text)
            if Formula.isWorthSolving(text) { remember(Calculation(id: UUID(), formula: text, result: result)) }
            text = Self.plain(result)
            isResult = true
        } catch {
            problem = error
        }
    }

    // MARK: History

    private func remember(_ calculation: Calculation) {
        history = Array(([calculation] + history).prefix(Self.historyLimit))
        saveHistory()
    }

    func use(_ calculation: Calculation) {
        text = calculation.formula
        isResult = false
    }

    public func clearHistory() {
        history = []
        saveHistory()
    }

    /// Call after the switch for the history changed.
    public func saveHistory() { settings.history = settings.keepsHistory ? history : [] }

    /// The settings of a new installation. The history stays.
    public func resetSettings() {
        settings.reset()
        saveHistory()
    }

    // MARK: Results

    /// Copies the result, as a number that other apps can read.
    func copy(_ value: Double? = nil) {
        guard let value = value ?? preview ?? (try? solve(text)) else { return }
        copyText(Self.plain(value))
    }

    public func copyText(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    /// Fifteen digits are what a number of this kind holds, so 0.1 + 0.2 is 0.3.
    nonisolated static func format(_ value: Double, locale: Locale = .current, isGrouped: Bool = true) -> String {
        let size = abs(value)
        if size != 0, size >= 1e15 || size < 1e-9 {
            return value.formatted(
                .number.notation(.scientific).precision(.significantDigits(1...10)).locale(locale))
        }
        // Without this, minus zero would show its sign.
        return (value == 0 ? 0 : value).formatted(
            .number.precision(.significantDigits(1...15)).grouping(isGrouped ? .automatic : .never).locale(locale))
    }

    /// In digits that `Formula` reads, whatever digits the region uses.
    nonisolated static func plain(_ value: Double) -> String {
        format(value, locale: Locale(identifier: Formula.Comma.local == .decimal ? "de_DE" : "en_US"), isGrouped: false)
    }
}
