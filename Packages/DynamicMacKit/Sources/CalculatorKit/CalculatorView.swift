import DesignSystem
import DropletKit
import SwiftUI

public final class CalculatorDroplet: Droplet {
    public let info = DropletInfo(
        id: "calculator", name: "Calculator", symbol: "plus.forwardslash.minus",
        summary: "Works out whole formulas, with a history.", placement: .page)
    public let calculator: Calculator

    public init(calculator: Calculator) {
        self.calculator = calculator
    }

    public func start() {}
    public func stop() {}
    public func makeView() -> AnyView { AnyView(CalculatorView(calculator: calculator)) }
}

/// The calculator, as large as the place it is in.
public struct CalculatorView: View {
    private let calculator: Calculator
    /// In a window the keyboard belongs to the calculator from the start.
    private let isWindow: Bool
    @Environment(\.takeKeyboard) private var takeKeyboard
    @FocusState private var isTyping: Bool

    public init(calculator: Calculator, isWindow: Bool = false) {
        self.calculator = calculator
        self.isWindow = isWindow
    }

    public var body: some View {
        HStack(spacing: Spacing.small) {
            VStack(spacing: Spacing.small) {
                display
                Keypad(calculator: calculator, isLarge: isWindow)
            }
            .padding(Spacing.medium)
            .cardSurface(radius: Radius.widget)
            HistoryList(calculator: calculator)
                .frame(width: isWindow ? 240 : 200)
                .cardSurface(radius: Radius.widget)
        }
        // The field has to be in the window first.
        .onAppear { if isWindow { Task { isTyping = true } } }
    }

    private var display: some View {
        VStack(alignment: .trailing, spacing: 0) {
            HStack(spacing: Spacing.hair) {
                angle
                IconButton("Undo", symbol: "arrow.uturn.backward") { calculator.undo() }
                    .disabled(calculator.undoSteps.isEmpty)
                IconButton("Copy Result", symbol: "doc.on.doc") { calculator.copy() }
                    .disabled(calculator.text.isEmpty)
                Spacer(minLength: 0)
                Text(line).font(.callout).monospacedDigit().lineLimit(1)
                    .foregroundStyle(calculator.problem == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.orange))
                    .accessibilityLabel(calculator.problem == nil ? "Result so far \(line)" : line)
            }
            .frame(height: 24)
            TextField(
                "0",
                text: Binding {
                    calculator.text
                } set: {
                    calculator.typed($0)
                }
            )
            .textFieldStyle(.plain)
            .font(.system(size: isWindow ? 34 : 24, weight: .light))
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
            .focused($isTyping)
            .onSubmit {
                calculator.equals()
                // Return would otherwise select the text.
                isTyping = true
            }
            .onTapGesture {
                takeKeyboard()
                isTyping = true
            }
            .accessibilityLabel("Formula")
        }
    }

    private var line: String {
        if let problem = calculator.problem { return problem.text }
        return calculator.preview.map { "= " + Calculator.format($0) } ?? ""
    }

    @ViewBuilder private var angle: some View {
        let settings = calculator.settings
        if settings.isScientific {
            Button(settings.usesDegrees ? "Deg" : "Rad") { settings.usesDegrees.toggle() }
                .buttonStyle(.plain)
                .font(.badge)
                .foregroundStyle(.secondary)
                .padding(.horizontal, Spacing.small)
                .frame(height: 20)
                .background(.primary.opacity(0.1), in: .capsule)
                .help(settings.usesDegrees ? "Angles are in degrees" : "Angles are in radians")
                .accessibilityLabel(settings.usesDegrees ? "Degrees" : "Radians")
        }
        IconButton(
            settings.isScientific ? "Fewer Keys" : "Scientific Keys", symbol: "function",
            isSelected: settings.isScientific
        ) { settings.isScientific.toggle() }
    }
}

private struct Keypad: View {
    struct Key: Hashable {
        let title: String
        /// What it types. Without it the title.
        var text: String?
        var name: String?

        init(_ title: String, _ text: String? = nil, _ name: String? = nil) {
            (self.title, self.text, self.name) = (title, text, name)
        }
    }

    let calculator: Calculator
    let isLarge: Bool

    private static let scientific = [
        [Key("("), Key(")"), Key("xʸ", "^", "To the power of"), Key("√", "√(", "Square root")],
        [Key("sin", "sin("), Key("cos", "cos("), Key("tan", "tan("), Key("π", nil, "Pi")],
        [
            Key("sin⁻¹", "asin(", "Arc sine"), Key("cos⁻¹", "acos(", "Arc cosine"),
            Key("tan⁻¹", "atan(", "Arc tangent"), Key("e"),
        ],
        [Key("ln", "ln("), Key("log", "log("), Key("eˣ", "exp(", "E to the power of"), Key("x!", "!", "Factorial")],
        [
            Key("x²", "^2", "Squared"), Key("1/x", "^-1", "One divided by it"), Key("|x|", "abs(", "Absolute value"),
            Key("∛", "cbrt(", "Cube root"),
        ],
    ]
    private static let clear = Key("C", nil, "Clear")
    private static let back = Key("⌫", nil, "Delete")
    private static let equals = Key("=", nil, "Equals")
    private static let basic = [
        [clear, back, Key("%", nil, "Percent"), Key("÷", nil, "Divide")],
        [Key("7"), Key("8"), Key("9"), Key("×", nil, "Multiply")],
        [Key("4"), Key("5"), Key("6"), Key("−", nil, "Subtract")],
        [Key("1"), Key("2"), Key("3"), Key("+", nil, "Add")],
        [
            Key("0"), Key(Formula.Comma.local == .decimal ? "," : ".", nil, "Decimal point"),
            Key("Ans", "ans", "Last result"), equals,
        ],
    ]

    var body: some View {
        let gap: CGFloat = isLarge ? Spacing.small : 5
        Grid(horizontalSpacing: gap, verticalSpacing: gap) {
            ForEach(0..<5, id: \.self) { row in
                GridRow {
                    if calculator.settings.isScientific {
                        ForEach(Self.scientific[row], id: \.self) { key($0, isQuiet: true) }
                    }
                    ForEach(Self.basic[row], id: \.self) { key($0) }
                }
            }
        }
    }

    private func key(_ key: Key, isQuiet: Bool = false) -> some View {
        KeyButton(
            key: key, size: (isLarge ? 18 : 14) - (isQuiet ? 2 : 0),
            style: key == Self.equals
                ? .equals
                : "÷×−+".contains(key.title)
                    ? .sign : isQuiet || [Self.clear, Self.back].contains(key) ? .quiet : .digit
        ) {
            switch key {
            case Self.clear: calculator.clear()
            case Self.back: calculator.deleteLast()
            case Self.equals: calculator.equals()
            default: calculator.press(key.text ?? key.title)
            }
        }
    }
}

private struct KeyButton: View {
    enum Style { case digit, quiet, sign, equals }

    let key: Keypad.Key
    let size: CGFloat
    let style: Style
    let action: () -> Void
    @Environment(\.look) private var look
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Text(key.title)
                .font(.system(size: size, weight: .medium, design: .rounded))
                .foregroundStyle(
                    style == .equals
                        ? AnyShapeStyle(.white) : style == .sign ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary)
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    style == .equals
                        ? AnyShapeStyle(look.accent.opacity(isHovered ? 0.8 : 1))
                        : AnyShapeStyle(.primary.opacity((style == .quiet ? 0.05 : 0.1) + (isHovered ? 0.08 : 0))),
                    in: .rect(cornerRadius: Radius.control, style: .continuous)
                )
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityLabel(key.name ?? key.title)
    }
}

private struct HistoryList: View {
    let calculator: Calculator

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.snug) {
            HStack(spacing: 0) {
                Text("History").font(.cardTitle).padding(.leading, Spacing.small)
                Spacer(minLength: 0)
                IconButton("Clear History", symbol: "trash") { calculator.clearHistory() }
                    .disabled(!calculator.hasHistory)
            }
            if calculator.hasHistory {
                ScrollView {
                    LazyVStack(spacing: Spacing.hair) {
                        ForEach(calculator.history) { HistoryRow(calculation: $0, calculator: calculator) }
                    }
                }
                .scrollIndicators(.never)
            } else {
                Text("Your results show up here. Click one to use it again.")
                    .font(.detail).foregroundStyle(.secondary)
                    .padding(.horizontal, Spacing.small)
                Spacer(minLength: 0)
            }
        }
        .padding(Spacing.small)
    }
}

private struct HistoryRow: View {
    let calculation: Calculation
    let calculator: Calculator
    @State private var isHovered = false

    var body: some View {
        Button {
            calculator.use(calculation)
        } label: {
            VStack(alignment: .trailing, spacing: 0) {
                Text(calculation.formula).font(.caption).foregroundStyle(.secondary)
                Text(Calculator.format(calculation.result)).font(.control)
            }
            .monospacedDigit()
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.horizontal, Spacing.small)
            .padding(.vertical, Spacing.tiny)
            .rowSurface(isSelected: false, isHovered: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .contextMenu {
            Button("Copy Result") { calculator.copy(calculation.result) }
            Button("Copy Formula") { calculator.copyText(calculation.formula) }
        }
        .accessibilityLabel("\(calculation.formula) equals \(Calculator.format(calculation.result))")
    }
}
