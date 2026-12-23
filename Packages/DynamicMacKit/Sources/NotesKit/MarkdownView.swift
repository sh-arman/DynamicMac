import DesignSystem
import SwiftUI

/// One paragraph of a note.
nonisolated enum MarkdownBlock: Equatable {
    case heading(Int, String)
    case text(String)
    case item(mark: String, text: String, level: Int)
    case task(isDone: Bool, text: String, line: Int)
    case quote(String)
    case code(String)
    case rule

    /// The common part of Markdown. Anything else stays the text it is.
    static func blocks(of note: String) -> [MarkdownBlock] {
        var blocks: [MarkdownBlock] = []
        var paragraph: [String] = []
        var code: [String]?
        func finish() {
            if !paragraph.isEmpty { blocks.append(.text(paragraph.joined(separator: "\n"))) }
            paragraph = []
        }
        for (number, line) in note.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.hasPrefix("```") {
                finish()
                if let lines = code { blocks.append(.code(lines.joined(separator: "\n"))) }
                code = code == nil ? [] : nil
            } else if code != nil {
                code?.append(String(line))
            } else if let block = block(text, indent: line.prefix(while: \.isWhitespace).count, line: number) {
                finish()
                blocks.append(block)
            } else if text.isEmpty {
                finish()
            } else {
                paragraph.append(text)
            }
        }
        finish()
        // The end of the note also ends its code.
        if let lines = code { blocks.append(.code(lines.joined(separator: "\n"))) }
        return blocks
    }

    private static func block(_ text: String, indent: Int, line: Int) -> MarkdownBlock? {
        if text.count >= 3, let sign = text.first, "-*_".contains(sign), text.allSatisfy({ $0 == sign }) {
            return .rule
        }
        let sharps = text.prefix { $0 == "#" }.count
        if (1...6).contains(sharps), text.dropFirst(sharps).first == " " {
            return .heading(sharps, text.dropFirst(sharps).trimmingCharacters(in: .whitespaces))
        }
        if text.hasPrefix(">") { return .quote(text.dropFirst().trimmingCharacters(in: .whitespaces)) }
        if text.count > 1, "-*+".contains(text.prefix(1)), text.dropFirst().first == " " {
            let rest = text.dropFirst(2).trimmingCharacters(in: .whitespaces)
            for (mark, isDone) in [("[ ]", false), ("[x]", true), ("[X]", true)] where rest.hasPrefix(mark) {
                return .task(isDone: isDone, text: rest.dropFirst(3).trimmingCharacters(in: .whitespaces), line: line)
            }
            return .item(mark: "•", text: rest, level: indent / 2)
        }
        let digits = text.prefix { $0.isASCII && $0.isNumber }
        if !digits.isEmpty, digits.count < 4, text.dropFirst(digits.count).hasPrefix(". ") {
            return .item(
                mark: "\(digits).", text: text.dropFirst(digits.count + 2).trimmingCharacters(in: .whitespaces),
                level: indent / 2)
        }
        return nil
    }

    /// Checks or unchecks the task in this line.
    static func toggleTask(at line: Int, in note: String) -> String {
        var lines = note.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard lines.indices.contains(line) else { return note }
        for (old, new) in [("[ ]", "[x]"), ("[x]", "[ ]"), ("[X]", "[ ]")] {
            if let range = lines[line].range(of: old) {
                lines[line].replaceSubrange(range, with: new)
                break
            }
        }
        return lines.joined(separator: "\n")
    }
}

struct MarkdownView: View {
    let text: String
    let size: CGFloat
    let change: (String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: size * 0.6) {
                ForEach(Array(MarkdownBlock.blocks(of: text).enumerated()), id: \.offset) { view($0.element) }
            }
            .font(.system(size: size))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 5)
        }
        // A note can hold text from anywhere, so a link in it may open a page or a mail, but no file or app.
        .environment(
            \.openURL,
            OpenURLAction {
                ["https", "http", "mailto"].contains($0.scheme?.lowercased()) ? .systemAction : .discarded
            })
    }

    @ViewBuilder private func view(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            inline(text).font(.system(size: size * [1.7, 1.4, 1.2][min(level, 3) - 1], weight: .semibold))
                .accessibilityAddTraits(.isHeader)
        case .text(let text): inline(text)
        case .item(let mark, let text, let level):
            HStack(alignment: .firstTextBaseline, spacing: Spacing.snug) {
                Text(mark).foregroundStyle(.secondary).monospacedDigit()
                inline(text)
            }
            .padding(.leading, CGFloat(min(level, 5)) * size)
        case .task(let isDone, let text, let line):
            HStack(alignment: .firstTextBaseline, spacing: Spacing.snug) {
                Button {
                    change(MarkdownBlock.toggleTask(at: line, in: self.text))
                } label: {
                    Image(systemName: isDone ? "checkmark.circle.fill" : "circle").foregroundStyle(.tint)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isDone ? "Done: \(text)" : "To do: \(text)")
                inline(text).strikethrough(isDone).foregroundStyle(isDone ? .secondary : .primary)
            }
        case .quote(let text):
            inline(text).foregroundStyle(.secondary).padding(.leading, Spacing.small)
                .overlay(alignment: .leading) { Capsule().fill(.tertiary).frame(width: 3) }
        case .code(let text):
            Text(text).font(.system(size: size * 0.9, design: .monospaced))
                .padding(Spacing.small)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.primary.opacity(0.07), in: .rect(cornerRadius: Radius.small))
        case .rule: Divider()
        }
    }

    private func inline(_ text: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return Text((try? AttributedString(markdown: text, options: options)) ?? AttributedString(text))
    }
}
