import SwiftUI

struct HistoryPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PressedLabel(configuration: configuration)
    }

    private struct PressedLabel: View {
        let configuration: ButtonStyle.Configuration
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @State private var began: TimeInterval?
        @State private var lifted = false

        var body: some View {
            configuration.label
                .padding(.horizontal, 18)
                .frame(height: 46)
                .background {
                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                        .fill(Color(uiColor: Nest.pair(0xcbcbcb, 0x434343)))
                        .shadow(color: .black.opacity(0.24), radius: 16, y: 4)
                        .opacity(lifted ? 0.94 : 0)
                }
                .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 15, style: .continuous))
                .scaleEffect(lifted && !reduceMotion ? 1.08 : 1, anchor: .leading)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .contentShape(Rectangle())
                .onChange(of: configuration.isPressed) { _, pressed in
                    let now = ProcessInfo.processInfo.systemUptime
                    if pressed {
                        began = now
                        withAnimation(.easeOut(duration: reduceMotion ? 0.1 : 0.34)) { lifted = true }
                    } else {
                        // SwiftUI ends the button press before the native context preview is on screen.
                        let elapsed = now - (began ?? now)
                        let hold = elapsed > 0.15 && !reduceMotion ? max(0, 0.70 - elapsed) : 0
                        withAnimation(.easeOut(duration: 0.18).delay(hold)) { lifted = false }
                        began = nil
                    }
                }
        }
    }
}

/// Previews are read-only snapshots. They never select a thread or interrupt a response.
struct HistoryPreview: View {
    let item: ThreadRecord
    let available: CGSize
    let accent: ChatAccent

    var body: some View {
        let width = max(240, available.width - 32)
        Group {
            if let summary = item.assistantSummary {
                VStack(spacing: 8) {
                    Circle().fill(Color(uiColor: Nest.pair(0xededf0, 0x29292b)))
                        .overlay(Circle().strokeBorder(.primary.opacity(0.2), lineWidth: 1))
                        .frame(width: 74, height: 74)
                    Text(item.title).font(.system(size: 19, weight: .semibold))
                    Text(summary).font(.system(size: 16)).multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                    HStack(spacing: 4) {
                        Text("由")
                        Text("ChatNest").padding(.horizontal, 8).padding(.vertical, 4)
                            .background(.secondary.opacity(0.08), in: Capsule())
                    }.font(.system(size: 14, weight: .semibold)).foregroundStyle(.secondary)
                }
                .frame(width: width, height: min(width, available.height * 0.48))
            } else {
                VStack(alignment: .leading, spacing: 20) {
                    ForEach(item.messages.suffix(4)) { message in
                        if message.author == .user {
                            userText(message.text, quote: message.quote, width: width)
                        } else {
                            MarkdownBody(String(message.text.suffix(640)))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    if !item.draft.isEmpty { userText(item.draft, width: width) }
                }
                .font(.system(size: 17))
                .lineSpacing(5)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(width: width, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxHeight: min(404, available.height * 0.48), alignment: .bottom)
                .clipped()
            }
        }
        .foregroundStyle(Color(uiColor: Nest.ink))
        .background(Color(uiColor: Nest.canvas))
    }

    private func userText(_ text: String, quote: String? = nil, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let quote {
                HStack(spacing: 6) {
                    Image(uiImage: ChatIcon.quote).renderingMode(.template)
                    Text(verbatim: quote).lineLimit(1)
                }.font(.system(size: 16, weight: .medium))
            }
            Text(verbatim: String(text.suffix(280)))
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .foregroundStyle(Color(uiColor: accent.bubbleInk))
        .background(Color(uiColor: accent.bubble), in: RoundedRectangle(cornerRadius: Nest.bubbleRadius))
        .frame(maxWidth: width * 0.70, alignment: .trailing)
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
