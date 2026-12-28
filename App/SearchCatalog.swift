import Foundation

enum SearchCategory: String, CaseIterable {
    case all = "全部", chats = "聊天", pages = "页面", images = "图像", documents = "文档"
}

struct SearchEntry: Identifiable {
    let id: UUID
    let kind: SearchCategory
    let title: String
    let text: String
    var pinned = false

    init(_ thread: ThreadRecord) {
        id = thread.id
        kind = .chats
        title = thread.title
        pinned = thread.pinned
        text =
            (thread.messages.map { message in
                if message.author == .assistant { return ReplyExcerpt.plain(message.text) }
                return [message.text, message.quote].compactMap { $0 }.joined(separator: " ")
            } + [thread.draft]).joined(separator: " ").split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
    private init(_ kind: SearchCategory, _ title: String, _ text: String) {
        id = UUID()
        self.kind = kind
        self.title = title
        self.text = text
    }
    static let examples = [
        SearchEntry(.pages, "观星页面使用指南", "从猎户座 Orion 开始吧。找到腰带上的三颗亮星，再试着辨认周围的星座。"),
        SearchEntry(.images, "冬夜星图", "猎户座 Orion · 腰带与四颗亮星"),
        SearchEntry(.documents, "观星清单.txt", "星图、手电筒、笔记本和外套。\n记录日期、地点和天气。"),
    ]

    func preview(for query: String) -> String {
        guard kind == .chats else { return kind.rawValue }
        guard !text.isEmpty else { return kind.rawValue }
        guard !query.isEmpty, let match = text.localizedStandardRange(of: query) else {
            return String(text.prefix(17)) + (text.count > 17 ? "…" : "")
        }
        let start = text.index(match.lowerBound, offsetBy: -9, limitedBy: text.startIndex) ?? text.startIndex
        return (start == text.startIndex ? "" : "…") + String(text[start...].prefix(80))
    }
}

struct SearchCatalog {
    let entries: [SearchEntry]
    let recent: [SearchEntry]

    init(threads: [ThreadRecord], opened: [UUID], archived: Bool) {
        let chats = threads.filter {
            $0.archived == archived && (!$0.messages.isEmpty || !$0.draft.isEmpty)
        }.map(SearchEntry.init)
        let items = chats + (archived ? [] : SearchEntry.examples)
        entries = items
        let history = opened.compactMap { id in items.first { $0.id == id } }
        recent = Array((history + chats.filter { !opened.contains($0.id) }).prefix(3))
    }

    func results(_ query: String, category: SearchCategory, pinnedOnly: Bool) -> [SearchEntry] {
        entries.filter { entry in
            (category == .all || category == entry.kind)
                && (!pinnedOnly || entry.pinned)
                && (entry.title.localizedStandardContains(query) || entry.text.localizedStandardContains(query))
        }
    }
}
