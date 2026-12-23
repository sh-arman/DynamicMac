import Foundation

/// Finds text that is almost certainly a credential. It cannot recognize an ordinary password.
nonisolated enum SecretDetector {
    private static let patterns = [
        #"-----BEGIN [A-Z ]*PRIVATE KEY"#,
        #"\b(AKIA|ASIA)[0-9A-Z]{16}\b"#,
        #"\bgh[pousr]_[A-Za-z0-9]{36}"#,
        #"\bgithub_pat_[A-Za-z0-9_]{50}"#,
        #"\bglpat-[A-Za-z0-9_-]{20}"#,
        #"\bxox[abeoprs]-[A-Za-z0-9-]{10}"#,
        #"\bsk-[A-Za-z0-9_-]{20}"#,
        #"\b[rs]k_live_[A-Za-z0-9]{16}"#,
        #"\bAIza[0-9A-Za-z_-]{35}"#,
        #"(?<![A-Za-z0-9_-])eyJ[A-Za-z0-9_-]{10,}+\.eyJ[A-Za-z0-9_-]{10,}+\.[A-Za-z0-9_-]{10}"#,
        #"(?m)^[ \t]*(export )?[A-Z0-9_]*(PASSWORD|SECRET|TOKEN|API_KEY|ACCESS_KEY|PRIVATE_KEY)[A-Z0-9_]*[ \t]*=[ \t]*\S{8}"#,
    ]

    static func containsSecret(_ text: String) -> Bool {
        let text = String(text.prefix(200_000))
        return patterns.contains { text.range(of: $0, options: .regularExpression) != nil } || containsCardNumber(text)
    }

    /// Digits in one block, or in the groups printed on cards.
    private static let cardPattern =
        #"(?<![\d.+-])[2-6]\d{3}(?:[ -]?\d{4}[ -]?\d{4}[ -]?\d{4}(?:\d{3})?|[ -]?\d{6}[ -]?\d{4,5})(?![.-]?\d)"#

    private static func containsCardNumber(_ text: String) -> Bool {
        var start = text.startIndex
        while let match = text.range(
            of: cardPattern, options: .regularExpression,
            range: start..<text.endIndex)
        {
            if passesLuhn(text[match].compactMap(\.wholeNumberValue)) { return true }
            start = match.upperBound
        }
        return false
    }

    private static func passesLuhn(_ digits: [Int]) -> Bool {
        let sum = digits.reversed().enumerated().reduce(0) { sum, digit in
            let value = digit.offset.isMultiple(of: 2) ? digit.element : digit.element * 2
            return sum + (value > 9 ? value - 9 : value)
        }
        return sum.isMultiple(of: 10)
    }
}
