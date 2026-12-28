import Foundation

/// Produce a single line from the rendered reply, leaving user text and code literals intact.
enum ReplyExcerpt {
    static func plain(_ markdown: String) -> String {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let lines = Block.parse(markdown).compactMap { block -> String? in
            let source: String
            switch block {
            case .rule: return nil
            case .code(_, let code): return code
            case .paragraph(let s), .quote(let s), .title(_, let s), .bullet(_, let s): source = s
            }
            guard let rich = try? AttributedString(markdown: source, options: options) else { return source }
            return String(rich.characters)
        }
        return lines.joined(separator: " ").split(whereSeparator: { $0.isNewline }).joined(separator: " ")
    }
}
