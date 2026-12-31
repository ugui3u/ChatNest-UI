import Foundation

enum TableColumn: Equatable { case left, center, right }

struct MarkdownTable: Equatable {
    var columns: [TableColumn]
    var rows: [[String]]

    // Split only structural pipes. An escaped pipe and one inside inline code belong to the cell.
    static func cells(_ line: String) -> [String]? {
        guard line.contains("|") else { return nil }
        var row = [String](), current = "", code = 0, rest = line[...]
        var pipe = false, trailing = false
        while let c = rest.popFirst() {
            trailing = false
            if c == "\\", let next = rest.first {
                if next != "|" { current.append(c) }
                current.append(rest.removeFirst())
            } else if c == "`" {
                let n = 1 + rest.prefix(while: { $0 == "`" }).count
                rest = rest.dropFirst(n - 1)
                let marker = String(repeating: "`", count: n)
                if n == code { code = 0 }
                else if code == 0 && rest.contains(marker) { code = n }
                current += marker
            } else if c == "|" && code == 0 {
                if pipe || !current.isEmpty { row.append(current.trimmingCharacters(in: .whitespaces)) }
                pipe = true; trailing = true; current = ""
            } else { current.append(c) }
        }
        if !trailing { row.append(current.trimmingCharacters(in: .whitespaces)) }
        return pipe && !row.isEmpty ? row : nil
    }

    static func alignment(_ line: String) -> [TableColumn]? {
        guard line.contains("-"), let cells = cells(line) else { return nil }
        var columns = [TableColumn]()
        for var cell in cells {
            let left = cell.first == ":", right = cell.last == ":"
            if left { cell.removeFirst() }
            if right && !cell.isEmpty { cell.removeLast() }
            guard !cell.isEmpty, cell.allSatisfy({ $0 == "-" }) else { return nil }
            columns.append(right ? (left ? .center : .right) : .left)
        }
        return columns
    }

    mutating func append(_ cells: [String]) {
        // Preserve extra cells in imperfect imports, and pad a partial streaming row.
        let n = max(columns.count, cells.count)
        if n > columns.count {
            let padding = n - columns.count
            columns += Array(repeating: .left, count: padding)
            for i in rows.indices { rows[i] += Array(repeating: "", count: padding) }
        }
        rows.append(cells + Array(repeating: "", count: n - cells.count))
    }
}

enum Block: Equatable {
    case paragraph(String), title(Int, String), quote(String), bullet(String, String), code(String, String), rule
    case table(MarkdownTable)
    case imported(String, String, String)

    static func parse(_ source: String, streaming: Bool = false) -> [Block] {
        var result = [Block]()
        var lines = [String]()
        func flush() {
            if !lines.isEmpty {
                result.append(.paragraph(lines.joined(separator: "\n")))
                lines.removeAll(keepingCapacity: true)
            }
        }
        let parts = source.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
        let trimmed = parts.map { $0.trimmingCharacters(in: .whitespaces) }
        var i = 0
        while i < parts.count {
            let line = parts[i], text = trimmed[i]
            i += 1
            if text.isEmpty { flush(); continue }
            if streaming, i == parts.count, isPendingMarker(text) || text == "`" || text == "``" { break }
            if let symbol = text.first, symbol == "`" || symbol == "~",
               text.prefix(while: { $0 == symbol }).count >= 3 {
                flush()
                let count = text.prefix(while: { $0 == symbol }).count
                let lang = text.dropFirst(count).trimmingCharacters(in: .whitespaces)
                let start = i
                while i < parts.count && !(trimmed[i].count >= count && trimmed[i].allSatisfy { $0 == symbol }) { i += 1 }
                var end = i
                if streaming, end == parts.count, end > start, !trimmed[end-1].isEmpty,
                   trimmed[end-1].allSatisfy({ $0 == symbol }) { end -= 1 }
                result.append(.code(lang, parts[start..<end].joined(separator: "\n")))
                if i < parts.count { i += 1 }
                continue
            }
            if let head = MarkdownTable.cells(text) {
                let next = i < parts.count ? trimmed[i] : ""
                let pending = streaming && text.hasPrefix("|") && i >= parts.count - 1 &&
                    next.allSatisfy { "|-: \t".contains($0) }
                let align = MarkdownTable.alignment(next)
                if align?.count == head.count || pending {
                    flush()
                    let columns = align.flatMap { $0.count == head.count ? $0 : nil } ?? Array(repeating: .left, count: head.count)
                    var table = MarkdownTable(columns: columns, rows: [head])
                    i += 1
                    while i < parts.count, let row = MarkdownTable.cells(trimmed[i]) {
                        table.append(row)
                        i += 1
                    }
                    if streaming && i == parts.count - 1 && trimmed[i] == "|" { i += 1 }
                    result.append(.table(table))
                    continue
                }
            }
            if text.hasPrefix("<"), text.contains(">"), let tag = legacyContainer(text) {
                let start = i - 1
                var depth = 0, end = start
                repeat {
                    let l = trimmed[end]
                    for match in componentTags.matches(in: l, range: NSRange(l.startIndex..., in: l)) {
                        let ns = l as NSString
                        if ns.substring(with: match.range(at: 1)) != tag { continue }
                        let element = ns.substring(with: match.range)
                        if !element.hasSuffix("/>") { depth += element.hasPrefix("</") ? -1 : 1 }
                    }
                    end += 1
                } while depth > 0 && end < parts.count
                if depth == 0 {
                    flush()
                    let raw = parts[start..<end].joined(separator: "\n")
                    let title = tag == "AppBlock" ? "应用" : tag == "svg" ? "图形" : "卡片"
                    result.append(.imported(title, legacyText(raw, tag), raw))
                    i = end
                    continue
                }
            }
            if text.count >= 3, let c = text.first, "-*_".contains(c), text.allSatisfy({ $0 == c }) {
                flush(); result.append(.rule)
            } else if text.hasPrefix(">") {
                flush()
                var quote = [String(text.dropFirst()).trimmingCharacters(in: .whitespaces)]
                while i < parts.count, trimmed[i].hasPrefix(">") {
                    quote.append(trimmed[i].dropFirst().trimmingCharacters(in: .whitespaces))
                    i += 1
                }
                result.append(.quote(quote.joined(separator: "\n")))
            } else if let split = text.firstIndex(where: \.isWhitespace) {
                let mark = String(text[..<split])
                var rest = String(text[split...].drop(while: \.isWhitespace))
                if (1...6).contains(mark.count), mark.allSatisfy({ $0 == "#" }) {
                    flush(); result.append(.title(mark.count, rest))
                } else if ["-", "*", "+"].contains(mark) ||
                            ((mark.last == "." || mark.last == ")") && Int(mark.dropLast()) != nil) {
                    let indent = String(line.prefix(while: \.isWhitespace)).replacingOccurrences(of: "\t", with: "    ")
                    var marker = mark.count == 1 ? "•" : mark
                    if ["[ ] ", "[x] ", "[X] "].contains(String(rest.prefix(4))) {
                        marker = rest.hasPrefix("[ ]") ? "☐" : "☑"
                        rest = String(rest.dropFirst(4))
                    }
                    flush(); result.append(.bullet(indent + marker, rest))
                } else { lines.append(line) }
            } else { lines.append(line) }
        }
        flush()
        return result
    }

    var listItem: Bool { if case .bullet = self { return true }; return false }

    private static let componentTags = try! NSRegularExpression(pattern: #"</?(AppBlock|card|box|row|grid|svg|text)(?=[ >])[^>]*>"#)

    private static func legacyContainer(_ text: String) -> String? {
        for tag in ["AppBlock", "card", "box", "row", "grid", "svg", "text"] where text.hasPrefix("<\(tag) ") || text.hasPrefix("<\(tag)>") {
            return tag
        }
        return nil
    }

    // Imported components have no runtime here. Show readable labels and retain the full source.
    private static func legacyText(_ raw: String, _ tag: String) -> String {
        if tag == "AppBlock" {
            let first = String(raw.prefix(while: { !$0.isNewline }))
            if let match = first.range(of: #"title="[^"]+""#, options: .regularExpression) {
                return String(first[match].dropFirst(7).dropLast())
            }
            return ""
        }
        // Some cards keep their labels and rows in a literal data array. Decode data only.
        var readable = raw
        if raw.contains("{#each ") {
            let pattern = #"\{#each\s+(\[[^\n]+\])\s+as\s+\w+\}"#
            let ns = raw as NSString
            let arrays = try! NSRegularExpression(pattern: pattern)
            for match in arrays.matches(in: raw, range: NSRange(location: 0, length: ns.length)).reversed() {
                let value = ns.substring(with: match.range(at: 1))
                guard let data = try? JSONSerialization.jsonObject(with: Data(value.utf8)) as? [Any],
                      let range = Range(match.range, in: readable) else { continue }
                let lines = data.compactMap { item -> String? in
                    if let fields = item as? [String] { return fields.joined(separator: " · ") }
                    return item as? String
                }
                if !lines.isEmpty { readable.replaceSubrange(range, with: "\n" + lines.joined(separator: "\n") + "\n") }
            }
        }
        return readable.replacingOccurrences(of: #"<(?:br\s*/?|/(?:text|title|caption|row|box|grid-item))>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: #"</?[\w-]+\b[^>]*>"#, with: "", options: .regularExpression)
            .split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.contains("{") && !$0.contains("}") }.joined(separator: "\n")
    }
}

extension Block {
    private static func isPendingMarker(_ line: String) -> Bool {
        if ["-", "--", ">", "*", "**", "+", "|"].contains(line) { return true }
        if line.count <= 6 && line.allSatisfy({ $0 == "#" }) { return true }
        return line.last == "." && Int(line.dropLast()) != nil
    }

    /// Close unfinished inline spans only in the live rendering copy.
    static func streamingInline(_ text: String) -> String {
        guard text.contains("*") || text.contains("`") else { return text }
        var result = text
        var stack: [String] = []
        var rest = text[...]
        while let c = rest.popFirst() {
            if c == "\\" { _ = rest.popFirst(); continue }
            if c == "`" {
                if stack.last == "`" {
                    stack.removeLast()
                } else if rest.isEmpty {
                    result.removeLast()
                } else {
                    stack.append("`")
                }
            } else if c == "*", stack.last != "`" {
                let marker = rest.first == "*" ? "**" : "*"
                if marker == "**" { rest.removeFirst() }
                if stack.last == marker {
                    stack.removeLast()
                } else if rest.isEmpty {
                    result.removeLast(marker.count)
                } else if rest.first?.isWhitespace == false {
                    stack.append(marker)
                }
            }
        }
        return result + stack.reversed().joined()
    }
}

extension Block {
    private static let importTokens = try! NSRegularExpression(
        pattern: #"(`+)[^\n]*?\1|<MemoryCite\s*/>|<Cite\s+refs?=[^>]*?/>|</?WritingBlock\b[^>]*>|<br\s*/?>|<AsyncImage\s+query="([^"]*)"[^>]*?/>"#)

    static func inlineText(_ text: String) -> AttributedString {
        var source = text
        if text.contains("<") {
            let input = text as NSString
            for m in importTokens.matches(in: text, range: NSRange(location: 0, length: input.length)).reversed() {
                let token = input.substring(with: m.range)
                if token.hasPrefix("`") { continue }
                let replacement: String
                if token.hasPrefix("<br") { replacement = "\n" }
                else if token.hasPrefix("<MemoryCite") { replacement = "〔记忆〕" }
                else if token.hasPrefix("<Cite") { replacement = "〔引用〕" }
                else if token.hasPrefix("<AsyncImage") { replacement = "〔图片：" + input.substring(with: m.range(at: 2)) + "〕" }
                else { replacement = "" }
                if let range = Range(m.range, in: source) { source.replaceSubrange(range, with: replacement) }
            }
        }
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: source, options: options)) ?? AttributedString(source)
    }
}
