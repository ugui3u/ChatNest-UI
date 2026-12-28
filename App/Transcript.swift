import SwiftUI
import UIKit

struct MarkdownBody: View {
    let blocks: [Block]
    let streaming: Bool
    init(_ text: String, streaming: Bool = false) {
        blocks = Block.parse(text, streaming: streaming)
        self.streaming = streaming
    }

    private func inline(_ s: String, ink: Color = Color(uiColor: Nest.ink)) -> some View {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let preview = streaming ? Block.streamingInline(s) : s
        let rich = (try? AttributedString(markdown: preview, options: options)) ?? AttributedString(preview)
        return StreamText(value: rich, streaming: streaming, ink: ink)
    }

    @ViewBuilder private func render(_ block: Block) -> some View {
        switch block {
        case .paragraph(let s): inline(s)
        case .title(let level, let s):
            inline(s).font(.system(size: level == 1 ? 25 : level == 2 ? 22 : 19, weight: .semibold))
        case .quote(let s):
            inline(s, ink: Color(uiColor: Nest.muted)).foregroundStyle(Color(uiColor: Nest.muted))
                .padding(.leading, 15)
                .overlay(alignment: .leading) { Capsule().fill(Color.secondary.opacity(0.32)).frame(width: 4) }
        case .bullet(let marker, let s):
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(marker).fontWeight(.medium).frame(width: 30)
                inline(s)
            }
        case .rule: Divider()
        case .code(let language, let code):
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(language.isEmpty ? "代码" : language)
                    Spacer()
                    Button {
                        UIPasteboard.general.string = code
                    } label: {
                        Image(uiImage: ChatIcon.copy).renderingMode(.template)
                    }
                    .accessibilityLabel("复制代码")
                }.font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    StreamText(value: AttributedString(code), streaming: streaming).font(
                        .system(size: 14, design: .monospaced)
                    ).fixedSize()
                }
            }
            .padding(14)
            .background(Color.secondary.opacity(0.09), in: RoundedRectangle(cornerRadius: 16))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(blocks.indices, id: \.self) { i in
                let tight = i > 0 && blocks[i].listItem && blocks[i - 1].listItem
                render(blocks[i])
                    .padding(.vertical, max(0, Nest.leading - UIFont.systemFont(ofSize: Nest.body).lineHeight) / 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, i == 0 ? 0 : tight ? 2 : Nest.paragraph)
            }
        }
        .font(.system(size: Nest.body))
        .lineSpacing(max(0, Nest.leading - UIFont.systemFont(ofSize: Nest.body).lineHeight))
        .foregroundStyle(Color(uiColor: Nest.ink))
        .textSelection(.enabled)
    }
}

private struct Bubble: View {
    let message: Message
    let width: CGFloat
    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 5) {
                if let quote = message.quote {
                    HStack(spacing: 6) {
                        Image(uiImage: ChatIcon.quote).renderingMode(.template).offset(y: -1)
                        Text(verbatim: quote).lineLimit(1)
                    }.padding(.leading, 3)
                        .font(.system(size: 16, weight: .medium)).frame(
                            width: min(222, width - 32), alignment: .leading)
                }
                Text(verbatim: message.text).font(.system(size: 17)).lineSpacing(6).textSelection(.enabled)
            }
            .foregroundStyle(Color(uiColor: Nest.bubbleInk))
            .padding(.horizontal, 16)
            .padding(.vertical, 13.5)
            .background(Color(uiColor: Nest.bubble), in: RoundedRectangle(cornerRadius: Nest.bubbleRadius))
            .frame(maxWidth: width, alignment: .trailing)
            .contextMenu {
                Button("复制", systemImage: "doc.on.doc") { UIPasteboard.general.string = message.text }
            }
        }
    }
}

enum ReplyAction { case quote(String), speak(String), share(String), retry }

private struct ReplyTools: View {
    let text: String
    let latest: Bool
    let action: (ReplyAction) -> Void
    @State private var copied = false
    @State private var rating = 0
    private func icon(_ image: UIImage, size: CGFloat? = nil) -> some View {
        Image(uiImage: image).renderingMode(.template).resizable()
            .frame(width: size ?? image.size.width, height: size ?? image.size.height)
            .frame(width: 30, height: 38).contentShape(Rectangle())
    }
    var body: some View {
        HStack(spacing: 0) {
            Button {
                UIPasteboard.general.string = text
                copied = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { copied = false }
            } label: {
                icon(copied ? ChatIcon.copied : ChatIcon.copy)
            }.accessibilityLabel("复制")
            Menu {
                Button("有帮助", systemImage: "hand.thumbsup") { rating = 1 }
                Button("没有帮助", systemImage: "hand.thumbsdown") { rating = -1 }
            } label: {
                if rating == 0 {
                    icon(ChatIcon.feedback)
                } else {
                    icon(rating > 0 ? ChatIcon.liked : ChatIcon.disliked)
                }
            }
            .accessibilityLabel("反馈")
            Button {
                action(.speak(text))
            } label: {
                icon(ChatIcon.speaker)
            }.accessibilityLabel("朗读")
            Button {
                action(.share(text))
            } label: {
                icon(ChatIcon.share)
            }.accessibilityLabel("分享")
            Menu {
                Button("引用", systemImage: "text.quote") { action(.quote(text)) }
                if latest { Button("重新生成", systemImage: "arrow.clockwise") { action(.retry) } }
            } label: {
                icon(ChatIcon.ellipsis, size: 18)
            }.accessibilityLabel("更多操作")
        }
        .buttonStyle(.plain).foregroundStyle(Color(uiColor: Nest.muted))
        .padding(.leading, -6).offset(y: -3.75)
    }
}

struct Transcript: View {
    var messages: [Message] = []
    var phase: ChatStore.Phase = .idle
    var width: CGFloat = 402
    var action: (ReplyAction) -> Void = { _ in }
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(messages) { m in
                let last = m.id == messages.last?.id
                if m.author == .user {
                    Bubble(message: m, width: max(120, width * 0.75))
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        MarkdownBody(m.text, streaming: last && phase == .writing).padding(.top, 10)
                        if !last || phase == .idle {
                            ReplyTools(text: m.text, latest: last, action: action)
                        }
                    }
                }
            }
            if phase == .waiting {
                ThinkingLabel().padding(.top, 8)
            }
            if phase == .failed {
                Button("暂时无法回复，点按重试") { action(.retry) }
                    .accessibilityIdentifier("retry")
            }
        }
        .padding(.horizontal, Nest.margin)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct Greeting: View {
    var focused = false
    var start: () -> Void = {}
    var body: some View {
        VStack(spacing: 9) {
            Text("你好，今天过得怎么样？").font(.system(size: 17, weight: .semibold))
            Text("有什么让你感兴趣？").foregroundStyle(.secondary)
            if !focused {
                Button(action: start) {
                    HStack(spacing: 12) {
                        Image(systemName: "sparkle.magnifyingglass").font(.title2).foregroundStyle(
                            Color(uiColor: Nest.accent))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("今晚能看到哪些星星？").fontWeight(.medium)
                            Text("从一份简单的观星清单开始").foregroundStyle(.secondary)
                        }.font(.system(size: 14))
                        Spacer()
                    }
                    .padding(16).background(Color(uiColor: Nest.nav), in: RoundedRectangle(cornerRadius: 30))
                }.buttonStyle(.plain).padding(.top, 14).padding(.horizontal, 28)
            }
        }
        .foregroundStyle(Color(uiColor: Nest.ink))
        .frame(maxWidth: .infinity)
    }
}
