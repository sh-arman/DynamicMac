import Foundation

/// Reads a formula and works it out. It only knows numbers, operators and the functions below, so no text can make
/// it do anything else.
nonisolated struct Formula {
    enum Problem: Error, Equatable {
        /// Something is still missing, as while typing.
        case incomplete
        case divisionByZero, undefined, tooLarge, tooLong
        case unknown(String)

        var text: String {
            switch self {
            case .incomplete: "Something is missing"
            case .divisionByZero: "Cannot divide by zero"
            case .undefined: "Not defined"
            case .tooLarge: "Too large"
            case .tooLong: "Too long"
            case .unknown(let name): "“\(name)” is not known"
            }
        }
    }

    static let longest = 1000
    static let functions = [
        "sin", "cos", "tan", "asin", "acos", "atan", "sinh", "cosh", "tanh", "ln", "log", "log2", "exp", "sqrt",
        "cbrt", "abs", "round", "floor", "ceil",
    ]

    /// Whether there is anything to work out, and not only a number or a word.
    static func isWorthSolving(_ text: String) -> Bool {
        text.contains(where: \.isNumber) && text.contains { "+-−*×/÷^!%(√".contains($0) }
    }

    /// - Parameters:
    ///   - last: What `ans` stands for.
    ///   - comma: What a comma between digits means. It is the decimal sign in many countries.
    static func solve(
        _ text: String, last: Double = 0, usesDegrees: Bool = true, comma: Comma = .local
    ) throws(Problem) -> Double {
        guard text.count <= longest else { throw .tooLong }
        var parser = Formula(text: Array(text), last: last, usesDegrees: usesDegrees, comma: comma)
        let value = try parser.sum().number
        parser.skipSpace()
        guard parser.position == parser.text.count else {
            throw .unknown(String(parser.text[parser.position]))
        }
        return value
    }

    enum Comma {
        case decimal, grouping

        static var local: Comma { Locale.current.decimalSeparator == "," ? .decimal : .grouping }
    }

    private struct Value {
        var number: Double
        /// "10%" is a tenth, but "200 + 10%" adds a tenth of 200.
        var isPercent = false
    }

    private let text: [Character]
    private let last: Double
    private let usesDegrees: Bool
    private let comma: Comma
    private var position = 0
    private var depth = 0

    private init(text: [Character], last: Double, usesDegrees: Bool, comma: Comma) {
        self.text = text
        self.last = last
        self.usesDegrees = usesDegrees
        self.comma = comma
    }

    /// Text such as "((((" could otherwise use up the stack. Every way to go deeper passes here.
    private mutating func enter() throws(Problem) {
        guard depth < 200 else { throw .tooLong }
        depth += 1
    }

    // MARK: Grammar, from the weakest operator to the strongest

    private mutating func sum() throws(Problem) -> Value {
        var left = try product()
        while let sign = take("+-−") {
            let right = try product()
            let amount = right.isPercent ? left.number * right.number : right.number
            left = Value(number: try Self.checked(sign == "+" ? left.number + amount : left.number - amount))
        }
        return left
    }

    private mutating func product() throws(Problem) -> Value {
        var left = try signed()
        while true {
            if take("*×·") != nil {
                left = Value(number: try Self.checked(left.number * signed().number))
            } else if take("/÷:") != nil {
                let right = try signed().number
                guard right != 0 else { throw .divisionByZero }
                left = Value(number: try Self.checked(left.number / right))
            } else if startsValue {
                // "2π" and "3(4 + 1)" mean a product.
                left = Value(number: try Self.checked(left.number * power().number))
            } else {
                return left
            }
        }
    }

    private mutating func signed() throws(Problem) -> Value {
        try enter()
        defer { depth -= 1 }
        guard let sign = take("+-−") else { return try power() }
        var value = try signed()
        if sign != "+" { value.number.negate() }
        return value
    }

    /// Binds more than a sign, so -2^2 is -4, and goes from right to left, so 2^3^2 is 2^9.
    private mutating func power() throws(Problem) -> Value {
        try enter()
        defer { depth -= 1 }
        let base = try finished()
        guard take("^") != nil else { return base }
        let result = pow(base.number, try signed().number)
        guard !result.isNaN else { throw .undefined }
        if base.number == 0, result.isInfinite { throw .divisionByZero }
        return Value(number: try Self.checked(result))
    }

    /// A value with what follows it directly: a factorial or a percent sign.
    private mutating func finished() throws(Problem) -> Value {
        var value = try single()
        while let sign = take("!%") {
            if sign == "%" {
                value = Value(number: value.number / 100, isPercent: true)
            } else {
                guard value.number >= 0, value.number.rounded() == value.number else { throw .undefined }
                guard value.number <= 170 else { throw .tooLarge }
                value = Value(number: (0..<Int(value.number)).reduce(1) { $0 * Double($1 + 1) })
            }
        }
        return value
    }

    private mutating func single() throws(Problem) -> Value {
        skipSpace()
        guard position < text.count else { throw .incomplete }
        let first = text[position]
        if first.isASCII && first.isNumber || first == "." || first == "," { return Value(number: try number()) }
        if take("(") != nil {
            let value = try sum()
            // A missing bracket at the very end is what everyone means while typing.
            skipSpace()
            guard take(")") != nil || position == text.count else { throw .unknown(String(text[position])) }
            return Value(number: value.number)
        }
        if take("√") != nil { return Value(number: try apply("sqrt", to: power().number)) }
        if take("π") != nil { return Value(number: .pi) }
        guard first.isLetter else { throw ")*×·/÷:^!%".contains(first) ? .incomplete : .unknown(String(first)) }
        return Value(number: try named(name()))
    }

    private mutating func named(_ name: String) throws(Problem) -> Double {
        switch name {
        case "pi": return .pi
        case "e": return M_E
        case "ans": return last
        default:
            guard Self.functions.contains(name) else { throw .unknown(name) }
            skipSpace()
            guard position < text.count else { throw .incomplete }
            // "sin 30 + 1" is sin(30) + 1.
            return try apply(name, to: (text[position] == "(" ? single() : power()).number)
        }
    }

    // MARK: Reading

    private var startsValue: Bool {
        mutating get {
            skipSpace()
            guard position < text.count else { return false }
            let next = text[position]
            // Two numbers beside each other are a slip, not a product.
            return next.isLetter || next == "(" || next == "√"
        }
    }

    private mutating func skipSpace() {
        while position < text.count, text[position].isWhitespace { position += 1 }
    }

    private mutating func take(_ choices: String) -> Character? {
        skipSpace()
        guard position < text.count, choices.contains(text[position]) else { return nil }
        defer { position += 1 }
        return text[position]
    }

    private func isDigit(at index: Int) -> Bool {
        text.indices.contains(index) && text[index].isASCII && text[index].isNumber
    }

    private mutating func number() throws(Problem) -> Double {
        var digits = ""
        var hasPoint = false
        while position < text.count {
            let next = text[position]
            if isDigit(at: position) {
                digits.append(next)
            } else if next == "." || next == "," && comma == .decimal {
                guard !hasPoint else { throw .unknown(String(next)) }
                hasPoint = true
                digits.append(".")
            } else if next == ",", !hasPoint, !digits.isEmpty,
                (1...3).allSatisfy({ isDigit(at: position + $0) }), !isDigit(at: position + 4)
            {
                // "1,234"
            } else {
                break
            }
            position += 1
        }
        // "2e3" is 2000, but "2e" is twice e.
        if position < text.count, "eE".contains(text[position]) {
            let hasSign = text.indices.contains(position + 1) && "+-−".contains(text[position + 1])
            var end = position + (hasSign ? 2 : 1)
            if isDigit(at: end) {
                digits += hasSign && text[position + 1] != "+" ? "e-" : "e"
                while isDigit(at: end) {
                    digits.append(text[end])
                    end += 1
                }
                position = end
            }
        }
        guard digits != ".", let value = Double(digits.hasSuffix(".") ? digits + "0" : digits) else {
            throw .incomplete
        }
        return try Self.checked(value)
    }

    private mutating func name() -> String {
        var name = ""
        while position < text.count, text[position].isLetter, text[position] != "π" {
            name += text[position].lowercased()
            position += 1
        }
        if name == "log", position < text.count, text[position] == "2" {
            position += 1
            name = "log2"
        }
        return name
    }

    // MARK: Functions

    private func apply(_ name: String, to value: Double) throws(Problem) -> Double {
        let angle = usesDegrees ? value * .pi / 180 : value
        let back = usesDegrees ? 180 / Double.pi : 1
        let result: Double =
            switch name {
            case "sin": Self.clean(sin(angle))
            case "cos": Self.clean(cos(angle))
            case "tan":
                // At 90° the quotient is only so large because π is not exact.
                Self.clean(cos(angle)) == 0 ? .nan : Self.clean(tan(angle))
            case "asin": asin(value) * back
            case "acos": acos(value) * back
            case "atan": atan(value) * back
            case "sinh": sinh(value)
            case "cosh": cosh(value)
            case "tanh": tanh(value)
            case "ln": value > 0 ? log(value) : .nan
            case "log": value > 0 ? log10(value) : .nan
            case "log2": value > 0 ? Foundation.log2(value) : .nan
            case "exp": Foundation.exp(value)
            case "sqrt": value.squareRoot()
            case "cbrt": cbrt(value)
            case "abs": abs(value)
            case "round": value.rounded()
            case "floor": value.rounded(.down)
            default: value.rounded(.up)
            }
        guard !result.isNaN else { throw .undefined }
        return try Self.checked(result)
    }

    /// The sine of 180° should be 0 and not 0.0000000000000001.
    private static func clean(_ value: Double) -> Double { abs(value) < 1e-15 ? 0 : value }

    private static func checked(_ value: Double) throws(Problem) -> Double {
        guard value.isFinite else { throw .tooLarge }
        return value
    }
}
