import Foundation

/// Produce a single line from the rendered reply, leaving user text and code literals intact.
enum ReplyExcerpt {
    static func plain(_ markdown: String) -> String {
        func plainText(_ text: String) -> String { String(Block.inlineText(text).characters) }
        let lines = Block.parse(markdown).compactMap { block -> String? in
            let source: String
            switch block {
            case .rule: return nil
            case .table(let table): return table.rows.flatMap { $0.map(plainText) }.joined(separator: " ")
            case .imported(_, let summary, _): source = summary
            case .code(_, let code): return code
            case .paragraph(let s), .quote(let s), .title(_, let s), .bullet(_, let s): source = s
            }
            return plainText(source)
        }
        return lines.joined(separator: " ").split(whereSeparator: { $0.isNewline }).joined(separator: " ")
    }
}
