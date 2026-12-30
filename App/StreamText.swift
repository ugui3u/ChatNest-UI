import SwiftUI

/// One layout for the whole block. Repaint only while its newest text is fading in.
struct StreamText: View {
    let value: AttributedString
    let streaming: Bool
    var ink: Color = Color(uiColor: Nest.ink)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var trail = RevealTrail()

    var body: some View {
        Group {
            if reduceMotion || trail.batches.isEmpty {
                Text(value)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 60)) { _ in
                    Text(shaded(at: ProcessInfo.processInfo.systemUptime))
                }
            }
        }
        .onChange(of: value.characters.count, initial: true) { _, length in
            guard streaming else { return }
            trail.update(to: length, at: ProcessInfo.processInfo.systemUptime, streaming: !reduceMotion)
        }
        .task(id: trail.batches.last?.start) {
            guard let last = trail.batches.last else { return }
            let remaining = last.start + RevealTrail.duration - ProcessInfo.processInfo.systemUptime
            if remaining > 0 {
                do { try await Task.sleep(for: .seconds(remaining)) } catch { return }
            }
            guard !Task.isCancelled, last.start == trail.batches.last?.start else { return }
            trail.update(to: value.characters.count, at: ProcessInfo.processInfo.systemUptime, streaming: false)
        }
    }

    private func shaded(at now: TimeInterval) -> AttributedString {
        var result = value
        let count = value.characters.count
        for batch in trail.batches where now - batch.start < RevealTrail.duration {
            let bounds = batch.range.clamped(to: 0..<count)
            guard !bounds.isEmpty else { continue }
            let end = result.characters.index(result.endIndex, offsetBy: bounds.upperBound - count)
            let start = result.characters.index(end, offsetBy: -bounds.count)
            let opacity = RevealTrail.opacity(age: now - batch.start)
            let tint = Color(uiColor: Nest.pair(0x397b9d, 0x90c9e9))
            result[start..<end].foregroundColor = (opacity < 0.55 ? tint : ink).opacity(opacity)
        }
        return result
    }
}

/// Sweep a highlight through the glyphs without moving their baseline.
struct ThinkingLabel: View {
    var label = "正在思考"
    @State private var start = ProcessInfo.processInfo.systemUptime
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Text(label)
            .font(.system(size: 17))
            .foregroundStyle(Color(uiColor: Nest.pair(0x838383, 0x999999)))
            .overlay {
                if !reduceMotion {
                    TimelineView(.animation(minimumInterval: 1 / 60.0)) { _ in
                        let age = ProcessInfo.processInfo.systemUptime - start
                        let center = age.truncatingRemainder(dividingBy: 1.5) * 2.38 - 1.22
                        LinearGradient(
                            stops: [
                                .init(color: .clear, location: 0),
                                .init(color: .white.opacity(0.12), location: 0.21),
                                .init(color: .white.opacity(0.55), location: 0.36),
                                .init(color: .white.opacity(0.92), location: 0.5),
                                .init(color: .white.opacity(0.55), location: 0.64),
                                .init(color: .white.opacity(0.12), location: 0.79),
                                .init(color: .clear, location: 1),
                            ],
                            startPoint: .init(x: center - 0.75, y: 0.5),
                            endPoint: .init(x: center + 0.75, y: 0.5))
                    }
                    .mask(Text(label).font(.system(size: 17)))
                    .accessibilityHidden(true)
                }
            }
            .accessibilityIdentifier("waiting")
    }
}
