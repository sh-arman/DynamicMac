import AppKit
import CoreKit
import Testing

@testable import CalculatorKit

struct FormulaTests {
    private func solve(_ text: String, degrees: Bool = true, comma: Formula.Comma = .grouping) throws -> Double {
        try Formula.solve(text, last: 7, usesDegrees: degrees, comma: comma)
    }

    @Test(arguments: [
        ("2 + 3 * 4", 14), ("(2 + 3) × 4", 20), ("10 − 4 − 3", 3), ("100 ÷ 5 / 2", 10), ("2^3^2", 512), ("-2^2", -4),
        ("(-2)^2", 4), ("2^-1", 0.5), ("2 - -3", 5), ("3(4 + 1)", 15), ("2π - π", Double.pi), ("(1+2)(3+4)", 21),
        ("200 + 10%", 220), ("200 - 10%", 180), ("50 * 10%", 5), ("5! / 3!", 20), ("0!", 1), ("√16 + 1", 5),
        ("sqrt(9)", 3), ("1.5e3 + 1", 1501), ("2E-2", 0.02), ("1,234 + 1", 1235), (".5 + .5", 1), ("ans * 2", 14),
        ("log 1000", 3), ("ln(e)", 1), ("log2(8)", 3), ("cbrt(27)", 3), ("abs(-3)", 3), ("((1 + 2", 3),
        ("sin 30 + 1", 1.5), ("2sin(90)", 2),
    ])
    func followsTheOrderOfOperations(text: String, result: Double) throws {
        #expect(abs(try solve(text) - result) < 1e-12, "\(text)")
    }

    @Test func anglesHaveTheChosenUnit() throws {
        #expect(try solve("sin(180)") == 0 && solve("cos(90)") == 0)
        #expect(try solve("sin(π)", degrees: false) == 0)
        #expect(abs(try solve("asin(1)") - 90) < 1e-12)
        #expect(throws: Formula.Problem.undefined) { try solve("tan(90)") }
    }

    @Test func aCommaIsTheDecimalSignWhereItIs() throws {
        #expect(try solve("1,5 + 1", comma: .decimal) == 2.5)
        #expect(throws: Formula.Problem.unknown(",")) { try solve("1,5 + 1") }
    }

    @Test(arguments: [
        ("1/0", Formula.Problem.divisionByZero), ("0^-1", .divisionByZero), ("√(-1)", .undefined), ("ln 0", .undefined),
        ("(-8)^0.5", .undefined), ("1.5!", .undefined), ("171!", .tooLarge), ("9^9^9", .tooLarge), ("2 +", .incomplete),
        ("", .incomplete), ("()", .incomplete), ("* 2", .incomplete), ("2 $ 3", .unknown("$")), ("2 3", .unknown("3")),
        ("1.2.3", .unknown(".")), ("rm(1)", .unknown("rm")), ("2)", .unknown(")")),
    ])
    func saysWhatIsWrong(text: String, problem: Formula.Problem) {
        #expect(throws: problem, "\(text)") { try solve(text) }
    }

    @Test func longAndDeepTextIsRefusedInsteadOfCrashing() throws {
        for sign in ["(", "-", "√", "sin ", "2^", "abs("] {
            let text = String(repeating: sign, count: 1000 / sign.count)
            #expect(throws: Formula.Problem.self) { try solve(text) }
        }
        #expect(throws: Formula.Problem.tooLong) { try solve(String(repeating: "1", count: 1001)) }
        #expect(try solve(String(repeating: "1+", count: 499) + "1") == 500)
    }
}

final class CalculatorTests {
    private let defaults: UserDefaults
    private let pasteboard = NSPasteboard.withUniqueName()
    private let calculator: Calculator

    init() throws {
        defaults = try #require(UserDefaults(suiteName: "Calculator.\(UUID().uuidString)"))
        calculator = Calculator(defaults: defaults, pasteboard: pasteboard)
    }

    isolated deinit { pasteboard.releaseGlobally() }

    private func press(_ keys: String) { for key in keys { calculator.press(String(key)) } }

    @Test func aResultGoesOnWithASignAndStartsOverWithADigit() {
        press("2+3")
        #expect(calculator.preview == 5)
        calculator.equals()
        #expect(calculator.text == "5" && calculator.preview == nil)
        press("×2")
        calculator.equals()
        #expect(calculator.text == "10")
        calculator.typed("107")
        #expect(calculator.text == "7")
        #expect(calculator.history.map(\.result) == [10, 5])
    }

    @Test func deletesNamesWholeAndUndoesEveryStep() {
        press("1+")
        calculator.press("asin(")
        calculator.deleteLast()
        #expect(calculator.text == "1+")
        calculator.clear()
        #expect(calculator.text.isEmpty)
        calculator.undo()
        #expect(calculator.text == "1+")
        for _ in 0..<9 { calculator.undo() }
        #expect(calculator.text.isEmpty)
        calculator.deleteLast()
        #expect(calculator.text.isEmpty)
    }

    @Test func aProblemStaysOnlyUntilTheNextKey() {
        press("1÷0")
        #expect(calculator.preview == nil)
        calculator.equals()
        #expect(calculator.problem == .divisionByZero && calculator.text == "1÷0")
        press("1")
        #expect(calculator.problem == nil && !calculator.hasHistory)
    }

    @Test func historyIsSavedOnlyIfWanted() {
        for number in 1...60 {
            calculator.typed("\(number)+1")
            calculator.equals()
        }
        #expect(calculator.history.count == Calculator.historyLimit)
        #expect(Calculator(defaults: defaults, pasteboard: pasteboard).history == calculator.history)
        calculator.settings.keepsHistory = false
        calculator.saveHistory()
        #expect(calculator.hasHistory)
        #expect(!Calculator(defaults: defaults, pasteboard: pasteboard).hasHistory)
        calculator.resetSettings()
        #expect(calculator.settings.keepsHistory && calculator.hasHistory)
        calculator.clearHistory()
        #expect(!Calculator(defaults: defaults, pasteboard: pasteboard).hasHistory)
    }

    @Test func copiesANumberOtherAppsCanRead() {
        press("1000×1000")
        calculator.copy()
        #expect(pasteboard.string(forType: .string) == "1000000")
    }

    @Test func showsNumbersAsPeopleWriteThem() {
        let english = Locale(identifier: "en_US")
        #expect(Calculator.format(0.1 + 0.2, locale: english) == "0.3")
        #expect(Calculator.format(-0.0, locale: english) == "0")
        #expect(Calculator.format(1_234_567.5, locale: english) == "1,234,567.5")
        #expect(Calculator.format(1e20, locale: english) == "1E20")
        #expect(Calculator.format(2.5, locale: Locale(identifier: "de_DE")) == "2,5")
        #expect(calculator.result(of: "12*12")?.plain == "144")
        #expect(calculator.result(of: "notes") == nil && calculator.result(of: "2026") == nil)
    }
}
