import SwiftUI
import UIKit

struct MarkdownBody: View {
    @Environment(\.showReplyUsage) private var showUsage
    var systemSelection = true
    let blocks: [Block]
    let streaming: Bool
    var ask: ((String) -> Void)?
    init(_ text: String, streaming: Bool = false, systemSelection: Bool = true, ask: ((String) -> Void)? = nil) {
        self.ask = ask
        self.systemSelection = systemSelection
        blocks = Block.parse(text, streaming: streaming)
        self.streaming = streaming
    }

    @ViewBuilder private func inline(_ s: String, ink: UIColor = Nest.ink, size: CGFloat = Nest.body) -> some View {
        let (preview, cited) = prepared(s)
        let rich = Block.inlineText(preview)
        if cited {
            CitedText(value: rich, ask: streaming ? nil : ask)
        } else if let ask, !streaming {
            CitationLayout(value: rich, loaded: [:], ask: ask, chips: false, fontSize: size,
                           heading: size != Nest.body, ink: ink)
        } else {
            StreamText(value: rich, streaming: streaming, ink: Color(uiColor: ink))
        }
    }

    private func prepared(_ s: String) -> (String, Bool) {
        var preview = streaming ? Block.streamingInline(s) : s
        if streaming, let start = preview.range(of: "([", options: .backwards),
            !preview[start.lowerBound...].contains("))")
        {
            preview = String(preview[..<start.lowerBound])
        }
        let cited = preview.contains("](http") && preview.contains("([")
        if cited {
            preview = preview.replacingOccurrences(
                of: #"\((\[[^\]]+\]\(https?://[^\s]+?\))\)"#, with: "$1", options: .regularExpression)
        }
        return (preview, cited)
    }

    @ViewBuilder private func tableCell(_ text: String, column: TableColumn, header: Bool) -> some View {
        let (display, cited) = prepared(text)
        let rich = Block.inlineText(display)
        let alignment: NSTextAlignment = column == .right ? .right : column == .center ? .center : .left
        if streaming && !cited {
            StreamText(value: rich, streaming: true)
                .font(.system(size: Nest.body - 1, weight: header ? .semibold : .regular))
                .multilineTextAlignment(column == .right ? .trailing : column == .center ? .center : .leading)
                .frame(maxWidth: .infinity, alignment: column == .right ? .trailing : column == .center ? .center : .leading)
        } else {
            CitationLayout(value: rich, loaded: [:], ask: streaming ? nil : ask, chips: cited,
                           fontSize: Nest.body - 1, heading: header, alignment: alignment)
        }
    }

    private func tableView(_ table: MarkdownTable) -> some View {
        let natural = table.columns.indices.map { col -> CGFloat in
            let width = table.rows.map { row in
                row[col].prefix(36).reduce(CGFloat(0)) { $0 + ($1.isASCII ? 8.6 : 16) }
            }.max() ?? 0
            return max(74, min(232, width + 22))
        }
        let total = natural.reduce(0,+)
        return ScrollView(.horizontal) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(table.rows.indices, id: \.self) { i in
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(table.columns.indices, id: \.self) { j in
                            tableCell(table.rows[i][j], column: table.columns[j], header: i == 0)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 9)
                                .containerRelativeFrame(.horizontal) { available, _ in
                                    natural[j] + max(0, available - total) / CGFloat(natural.count)
                                }
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .overlay(alignment: .bottom) { Divider().opacity(i == 0 ? 1 : 0.55) }
                }
            }
            .padding(.bottom, 4)
        }
        .accessibilityIdentifier("markdownTable")
    }


    @ViewBuilder private func render(_ block: Block) -> some View {
        switch block {
        case .paragraph(let s): inline(s)
        case .title(let level, let s):
            let size: CGFloat = level == 1 ? 25 : level == 2 ? 22 : 19
            inline(s, size: size).font(.system(size: size, weight: .semibold))
        case .quote(let s):
            inline(s, ink: Nest.muted).foregroundStyle(Color(uiColor: Nest.muted))
                .padding(.leading, 15)
                .overlay(alignment: .leading) { Capsule().fill(Color.secondary.opacity(0.32)).frame(width: 4) }
        case .bullet(let marker, let s):
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(marker.trimmingCharacters(in: .whitespaces)).fontWeight(.medium).frame(minWidth: 30)
                    .padding(.leading, CGFloat(marker.prefix(while: { $0 == " " }).count) * 8)
                inline(s)
            }
        case .table(let table): tableView(table)
        case .imported(let label, let summary, let raw):
            VStack(alignment: .leading, spacing: 8) {
                if !summary.isEmpty { inline(summary) }
                DisclosureGroup("查看\(label)原文") {
                    Text(verbatim: raw).font(.system(size: 13, design: .monospaced)).textSelection(.enabled)
                }.font(.footnote)
            }
            .padding(14)
            .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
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
            .contextMenu {
                if let showUsage, !streaming {
                    messageOption("复制代码", ChatIcon.copy) { UIPasteboard.general.string = code }
                    messageOption("用量明细", UIImage(resource: .sdkBarChart), perform: showUsage)
                }
            }
        }
    }

    var body: some View {
        if systemSelection { content.textSelection(.enabled) } else { content }
    }
    private var content: some View {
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
    }
}

private func messageOption(_ title: String, _ image: UIImage, perform: @escaping () -> Void) -> some View {
    Button(action: perform) {
        Label { Text(title) } icon: { Image(uiImage: image).renderingMode(.template) }
    }
}

private struct Bubble: View {
    let accent: ChatAccent
    let message: Message
    let width: CGFloat
    let action: (ReplyAction) -> Void
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Nest.bubbleRadius)
        let prompt = message.text.isEmpty ? message.quote ?? "" : message.text
        VStack(alignment: .trailing, spacing: 8) {
            if let file = message.attachment {
                AttachmentChip(item: KernelAttachment(file))
            }
            let prefix = message.quote.map {
                Text(Image(uiImage: ChatIcon.quote.withRenderingMode(.alwaysTemplate))) + Text(verbatim: " “\($0)” ")
            } ?? Text("")
            (prefix + Text(verbatim: message.text))
                .font(.system(size: 17)).lineSpacing(6)
                .foregroundStyle(Color(uiColor: accent.bubbleInk))
                .padding(.horizontal, 16)
                .padding(.vertical, message.quote == nil ? 13.5 : 10)
                .background(Color(uiColor: accent.bubble), in: shape)
                .contentShape(.contextMenuPreview, shape)
                .contentShape(shape)
                .contextMenu {
                    Section(ChatPresentation.messageTime(message.sentAt)) {
                        messageOption("复制", ChatIcon.menuCopy) { UIPasteboard.general.string = prompt }
                        messageOption("选择文本", ChatIcon.selectText) { action(.selectText(prompt)) }
                        messageOption("分享提示", ChatIcon.menuShare) { action(.share(prompt)) }
                    }
                }
                .frame(maxWidth: width, alignment: .trailing)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

enum ReplyAction { case usage(Message), quote(String), selectText(String), speak(String), share(String), retry(UUID?, Bool), branch(UUID), parent(UUID) }

private struct ReplyTools: View {
    let message: Message
    let inherited: Bool
    let generating: Bool
    var text: String { message.text }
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
            if !inherited {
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
            }
            Menu {
                Section(message.sentAt == nil ? "时间未记录" : ChatPresentation.messageTime(message.sentAt)) {
                    messageOption("用量明细", UIImage(resource: .sdkBarChart)) { action(.usage(message)) }
                    messageOption("在新聊天中创建分支对话", ChatIcon.replyBranch) { action(.branch(message.id)) }
                        .disabled(generating)
                }
                Section(ChatPresentation.replyModelLabel(message.modelID)) {
                    messageOption("重试", ChatIcon.replyRetry) { action(.retry(message.id, false)) }
                        .disabled(generating)
                    messageOption("搜索网页", ChatIcon.replyWeb) { action(.retry(message.id, true)) }
                        .disabled(generating)
                }
            } label: {
                icon(ChatIcon.ellipsis, size: 18)
            }.menuOrder(.fixed).accessibilityLabel("更多操作")
        }
        .buttonStyle(.plain).foregroundStyle(Color(uiColor: Nest.muted))
        .padding(.leading, -6).offset(y: -3.75)
    }
}

struct Transcript: View {
    var accent: ChatAccent = .black
    var messages: [Message] = []
    var branch: Branch?
    var parentTitle: String?
    var pageStart = 0
    var previousSentAt: Date?
    var phase: ChatStore.Phase = .idle
    var progress = "正在思考"
    var pending: SearchRecord?
    var resize: () -> Void = {}
    var heightChanged: (CGFloat) -> Void = { _ in }
    var failure: String?
    var width: CGFloat = 402
    var earlier: (() -> Void)?
    var later: (() -> Void)?
    var action: (ReplyAction) -> Void = { _ in }
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if let earlier {
                Button("查看更早消息", action: earlier)
                    .disabled(phase == .waiting || phase == .writing)
                    .frame(maxWidth: .infinity)
            }
            ForEach(Array(messages.enumerated()), id: \.element.id) { offset, m in
                let position = offset + pageStart + 1
                let last = later == nil && m.id == messages.last?.id
                if m.author == .user {
                    let previous = offset == 0 ? previousSentAt : messages[offset - 1].sentAt
                    if ChatPresentation.showsTimeDivider(m, after: previous) {
                        Text(verbatim: ChatPresentation.messageTime(m.sentAt))
                            .font(.system(size: 13)).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .accessibilityIdentifier("timeDivider")
                    }
                    Bubble(accent: accent, message: m, width: max(120, width * 0.75), action: action)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        if let activity = m.activity {
                            SearchActivityView(record: activity, resize: resize).padding(.top, 6)
                            if activity.imagePreview == true {
                                ImageLoadingCard().padding(.top, 6)
                            }
                        }
                        if let photo = m.attachment?.photo {
                            GeneratedImageCard(photo: photo).padding(.top, 6)
                                .contextMenu {
                                    messageOption("用量明细", UIImage(resource: .sdkBarChart)) { action(.usage(m)) }
                                }
                        }
                        MarkdownBody(m.text, streaming: last && phase == .writing, systemSelection: false) {
                            action(.quote($0))
                        }
                        .environment(\.showReplyUsage, { action(.usage(m)) })
                        .accessibilityAction(named: "用量明细") { action(.usage(m)) }
                        .padding(.top, m.activity?.imagePreview == true ? -6 : 10)
                        .accessibilityAction(named: "选择文本") { action(.selectText(ReplyExcerpt.plain(m.text))) }
                        if !last || phase == .idle {
                            ReplyTools(message: m, inherited: position <= (branch?.count ?? 0),
                                       generating: phase == .waiting || phase == .writing, action: action)
                        }
                    }
                }
                if let branch, position == branch.count {
                    HStack(spacing: 12) {
                        Rectangle().frame(height: 0.5).opacity(0.35)
                        Button { action(.parent(branch.parent)) } label: {
                            (Text("分支自 ") + Text(verbatim: parentTitle ?? branch.title).underline(parentTitle != nil))
                                .lineLimit(1)
                        }
                        .accessibilityIdentifier("branchSource")
                        .disabled(parentTitle == nil || phase == .waiting || phase == .writing)
                        .layoutPriority(1)
                        Rectangle().frame(height: 0.5).opacity(0.35)
                    }
                    .font(.system(size: 14)).foregroundStyle(.secondary).buttonStyle(.plain)
                }
            }
            if phase == .waiting {
                if let pending {
                    VStack(alignment: .leading, spacing: 12) {
                        SearchActivityView(record: pending, resize: resize)
                        if pending.imagePreview == true || pending.generatingImage == true {
                            ImageDotField(demo: pending.imagePreview == true)
                        }
                    }.padding(.top, 8)
                } else {
                    ThinkingLabel(label: progress).padding(.top, 8)
                }
            }
            if let later {
                Button("查看较新消息", action: later).frame(maxWidth: .infinity)
            } else if phase == .failed {
                Button(failure.map { $0 + " 点按重试" } ?? "暂时无法回复，点按重试") { action(.retry(nil, false)) }
                    .accessibilityIdentifier("retry")
            }
        }
        .padding(.horizontal, Nest.margin)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.height
        } action: {
            heightChanged($0)
        }
    }
}

struct Greeting: View {
    @ObservedObject var preferences: PreferenceStore
    var variation = 0

    static func copy(hour: Int, variation: Int, nickname: String) -> (String, String) {
        let choices: [(String, String)]
        switch hour {
        case 5..<9:
            choices = [("早安", "今天想从哪儿开始？"), ("早呀", "醒来想到的第一件事是什么？"), ("早上好", "要一起理理今天的计划吗？")]
        case 9..<12:
            choices = [("上午好", "你想先做哪件事？"), ("早上好", "今天有什么新想法？"), ("上午好呀", "先聊聊手头的事？")]
        case 12..<14:
            choices = [("中午好", "上午过得怎么样？"), ("午安", "要来聊点轻松的吗？"), ("中午好呀", "下午有什么打算？")]
        case 14..<18:
            choices = [("下午好", "今天想聊点什么？"), ("下午好呀", "有什么想一起琢磨的？"), ("下午好", "这会儿想做点什么？")]
        case 18..<22:
            choices = [("晚上好", "今天过得怎么样？"), ("晚上好呀", "有什么想跟我分享的？"), ("晚上好", "今晚想聊点什么？")]
        default:
            choices = [("夜深了", "还想聊会儿吗？"), ("晚上好", "慢慢说，我在听。"), ("还没睡呀", "这会儿在想什么？")]
        }
        let line = choices[(hour + variation) % choices.count]
        let name = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return (line.0 + (name.isEmpty ? "" : "，" + name), line.1)
    }

    var body: some View {
        TimelineView(.everyMinute) { tick in
            let lines = Self.copy(hour: Calendar.current.component(.hour, from: tick.date),
                                  variation: variation, nickname: preferences.value.nickname)
            VStack(spacing: 6) {
                Text(verbatim: lines.0)
                    .foregroundStyle(Color(uiColor: Nest.pair(0x111111, 0xffffff)))
                    .accessibilityIdentifier("greeting")
                Text(verbatim: lines.1)
                    .foregroundStyle(Color(uiColor: Nest.pair(0x676767, 0xafafaf)))
                    .accessibilityIdentifier("greetingPrompt")
            }
            .font(.system(size: 19, weight: .regular))
            .lineLimit(1).minimumScaleFactor(0.7)
            .tracking(0.3)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity)
        }
    }
}
