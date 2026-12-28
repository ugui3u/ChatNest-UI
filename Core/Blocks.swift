import Foundation

enum Block: Equatable {
    case paragraph(String), title(Int, String), quote(String), bullet(String, String), code(String, String), rule

    static func parse(_ source: String, streaming: Bool = false) -> [Block] {
        var result = [Block]()
        var lines = [String]()
        var language: String?
        func flush() {
            let body = lines.joined(separator: "\n")
            if let language {
                result.append(.code(language, body))
            } else if !body.isEmpty {
                result.append(.paragraph(body))
            }
            lines.removeAll()
        }
        let parts = source.components(separatedBy: "\n")
        for (index, line) in parts.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            // A transport chunk can stop between the marker and its first content character.
            if streaming, index == parts.count - 1, !trimmed.isEmpty {
                if trimmed == "`" || trimmed == "``" { break }
                if language == nil && isPendingMarker(trimmed) { break }
            }
            if trimmed.hasPrefix("```") {
                flush()
                language = language == nil ? String(trimmed.dropFirst(3)) : nil
            } else if language != nil {
                lines.append(line)
            } else if trimmed.isEmpty {
                flush()
            } else if trimmed == "---" || trimmed == "***" {
                flush(); result.append(.rule)
            } else if trimmed.hasPrefix(">") {
                flush()
                result.append(.quote(String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)))
            } else if let split = trimmed.firstIndex(of: " ") {
                let mark = String(trimmed[..<split])
                let rest = String(trimmed[trimmed.index(after: split)...])
                if (1...6).contains(mark.count), mark.allSatisfy({ $0 == "#" }) {
                    flush(); result.append(.title(mark.count, rest))
                } else if ["-", "*", "+"].contains(mark) {
                    flush(); result.append(.bullet("•", rest))
                } else if mark.last == ".", Int(mark.dropLast()) != nil {
                    flush(); result.append(.bullet(mark, rest))
                } else {
                    lines.append(line)
                }
            } else {
                lines.append(line)
            }
        }
        flush()
        return result
    }

    var listItem: Bool { if case .bullet = self { return true }; return false }
}

extension Block {
    private static func isPendingMarker(_ line: String) -> Bool {
        if ["-", "--", ">", "*", "**", "+"].contains(line) { return true }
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
