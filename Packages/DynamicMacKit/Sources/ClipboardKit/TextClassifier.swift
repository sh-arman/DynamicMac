import Foundation
import PersistenceKit

nonisolated enum TextClassifier {
    static func kind(of text: String, isRich: Bool) -> ClipKind {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if ColorValue(trimmed) != nil { return .color }
        if webURL(trimmed) != nil { return .url }
        if looksLikeCode(trimmed) { return .code }
        return isRich ? .richText : .text
    }

    /// Only links that are safe to hand to the system: no `file:` or custom app schemes.
    static func webURL(_ text: String) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count < 4096, !text.contains(where: \.isWhitespace), let url = URL(string: text),
            let scheme = url.scheme?.lowercased()
        else { return nil }
        if scheme == "mailto" { return text.contains("@") ? url : nil }
        guard scheme == "https" || scheme == "http", url.host()?.isEmpty == false else { return nil }
        return url
    }

    private static let codeSignals = [
        #"(?m)[;{}]\s*$"#,
        #"(?m)^\s*(func|def|class|struct|enum|import|from|const|let|var|public|private|static|function|return|if|for|while|#include|package|namespace|@\w+)\b.*[({:=;]"#,
        #"(?i)\bselect\b.+\bfrom\b|\binsert into\b|\bcreate table\b"#,
        #"=>|->|::|&&|\|\||!=|=="#,
        #"</?[a-z][a-z0-9-]*(\s[^>]*)?>"#,
        #"^\s*[\[{]\s*("|\[|\{|\n)"#,
        #"\b\w+\([^)]*\)\s*[;{.]"#,
        #"(?m)^\s*(\$ |#!/|git |npm |brew |sudo |docker |curl |cd )"#,
    ]

    private static func looksLikeCode(_ text: String) -> Bool {
        let text = String(text.prefix(4000))
        return codeSignals.count { text.range(of: $0, options: .regularExpression) != nil } >= 2
    }
}

/// A CSS-style color, as copied from design tools and code.
nonisolated struct ColorValue: Equatable {
    let red: Double
    let green: Double
    let blue: Double
    let alpha: Double

    init?(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let values: [Double]
        if text.hasPrefix("#") {
            var digits = text.dropFirst().map(String.init)
            if digits.count == 3 || digits.count == 4 { digits = digits.flatMap { [$0, $0] } }
            guard digits.count == 6 || digits.count == 8 else { return nil }
            let pairs = stride(from: 0, to: digits.count, by: 2).map { UInt8(digits[$0] + digits[$0 + 1], radix: 16) }
            guard !pairs.contains(nil) else { return nil }
            values = pairs.compactMap(\.self).map { Double($0) / 255 }
        } else if text.hasPrefix("rgb"), let open = text.firstIndex(of: "("), text.hasSuffix(")") {
            let parts = text[text.index(after: open)...].dropLast()
                .split { $0 == "," || $0 == " " || $0 == "/" }.map { Double($0) }
            guard parts.count == 3 || parts.count == 4, !parts.contains(nil) else { return nil }
            values = parts.compactMap(\.self).enumerated().map { $0.offset < 3 ? $0.element / 255 : $0.element }
            guard values.allSatisfy({ (0...1).contains($0) }) else { return nil }
        } else {
            return nil
        }
        (red, green, blue) = (values[0], values[1], values[2])
        alpha = values.count == 4 ? values[3] : 1
    }
}
