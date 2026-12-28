import Foundation

/// Tracks newly displayed grapheme ranges. The chat history never stores animation state.
struct RevealTrail {
    struct Batch {
        var range: Range<Int>
        let start: TimeInterval
    }

    static let duration: TimeInterval = 0.44
    private(set) var batches: [Batch] = []
    private var count = 0

    mutating func update(to length: Int, at now: TimeInterval, streaming: Bool) {
        defer { count = length }
        // Closing Markdown markers can shorten the visible string.
        batches.removeAll { $0.range.lowerBound >= length || now - $0.start >= Self.duration }
        if let last = batches.last, length < last.range.upperBound {
            batches[batches.count - 1].range = last.range.lowerBound..<length
        }
        if streaming && length > count {
            batches.append(Batch(range: count..<length, start: now))
        }
    }

    static func opacity(age: TimeInterval) -> Double {
        let t = min(1, max(0, age / duration))
        return t * (1.35 - 0.35 * t)
    }
}
