import Foundation

struct ChatAttachment: Codable, Equatable, Sendable {
    let name: String
    var photo: String?
    var text: String?
    var prompt: String { photo == nil ? "请阅读这份文件。" : "请看看这张图片。" }
}

struct Message: Identifiable, Equatable, Sendable, Codable {
    enum Author: Sendable, Codable { case user, assistant }
    private(set) var id = UUID()
    let author: Author
    var text: String
    var quote: String?
    var attachment: ChatAttachment?
    var activity: SearchRecord?
    var modelID: String?
    var usageReceipt: UUID?
    var sentAt: Date?
    var imageDemo: Bool?
    init(_ author: Author, _ text: String, quote: String? = nil) {
        self.author = author
        self.text = text
        self.quote = quote
    }
}

struct Branch: Codable, Equatable {
    let parent: UUID
    let title: String
    let count: Int
}

struct ThreadRecord: Identifiable, Codable, Equatable {
    private(set) var id = UUID()
    var title: String
    var messages: [Message]
    var pinned = false
    var assistantSummary: String?
    var updatedAt = Date()
    var archived = false
    var projectKey: String?
    var branch: Branch?
    var draft = ""
    var quote: String?
}

enum ChatPresentation {
    static func messageTime(_ date: Date?, now: Date = .now, calendar: Calendar = .current) -> String {
        guard let date else { return "" }
        let parts = calendar.dateComponents([.month, .day, .hour, .minute], from: date)
        guard let month = parts.month, let day = parts.day, let hour = parts.hour, let minute = parts.minute
        else { return "" }
        let label: String
        if calendar.isDate(date, inSameDayAs: now) {
            label = "今天"
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
                  calendar.isDate(date, inSameDayAs: yesterday) {
            label = "昨天"
        } else {
            label = "\(month)月\(day)日"
        }
        return label + String(format: " %02d:%02d", hour, minute)
    }

    static func showsTimeDivider(_ message: Message, after previous: Date?) -> Bool {
        guard message.author == .user, let sent = message.sentAt, let previous else { return false }
        return sent.timeIntervalSince(previous) >= 3600
    }

    static func replyModelLabel(_ id: String?) -> String {
        guard let id = id?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty else {
            return "模型未记录"
        }
        return "已使用 " + modelDisplayName(id)
    }

    static func modelDisplayName(_ id: String) -> String {
        switch id.lowercased() {
        case "gpt-4o", "gpt-4o-wm": "GPT-4o"
        case "gpt-5.1", "gpt-5.1-wm": "GPT-5.1"
        case "gpt-5.6-sol", "gpt-5.6-sol-wm", "5.6 sol": "GPT-5.6 Sol"
        case "gpt-6-astra-wm": "GPT-6 Astra"
        case "gpt-6.2-astra-wm": "GPT-6.2 Astra"
        case "gpt-6.3-astra", "gpt-6.3-astra-wm", "6.3 astra": "GPT-6.3 Astra"
        default: id
        }
    }

    static func modelTitle(_ id: String) -> String {
        switch id {
        case "gpt-4o": "GPT-4o"
        case "gpt-5.1": "GPT-5.1"
        case "gpt-5.6-sol": "5.6 Sol"
        case "gpt-6.3-astra": "6.3 Astra"
        default: id
        }
    }

    // Count from the newest end. Paging never changes the history passed to the model.
    static let pageSize = 40
    static func page(count: Int, offset: Int) -> Range<Int> {
        let size = pageSize
        let end = count - min(max(offset, 0), max(0, count - 1) / size) * size
        return max(0, end - size)..<end
    }
}

struct Request: Sendable {
    let history: [Message]
    let model: String
    let effort: Int
    var searchOnce = false
}

protocol ChatService: Sendable {
    func reply(to request: Request) -> ReplyStream
}

struct MockService: ChatService {
    enum Failure: Error { case offline }
    var delay: UInt64 = 550
    var step: UInt64 = 65
    func reply(to request: Request) -> ReplyStream {
        AsyncThrowingStream { stream in
            let worker = Task {
                do {
                    try await Task.sleep(nanoseconds: delay * 1_000_000)
                    let input = request.history.last?.text ?? ""
                    if input == "/error" { throw Failure.offline }
                    let answer = input == "/long" ? Samples.long : Samples.markdown
                    var rest = answer[...]
                    while !rest.isEmpty {
                        try Task.checkCancellation()
                        let part = rest.prefix(2)
                        stream.yield(ReplyEvent(type: "delta", text: String(part)))
                        rest = rest.dropFirst(part.count)
                        try await Task.sleep(nanoseconds: step * 1_000_000)
                    }
                    stream.finish()
                } catch { stream.finish(throwing: error) }
            }
            stream.onTermination = { _ in worker.cancel() }
        }
    }
}

@MainActor
final class ChatStore {
    enum Phase: Equatable { case idle, waiting, writing, failed }
    private(set) var phase: Phase = .idle
    private(set) var items: [ThreadRecord]
    private(set) var selected: UUID
    private var index: Int { items.firstIndex { $0.id == selected }! }
    var current: ThreadRecord { items[index] }
    var active: Bool { phase == .waiting || phase == .writing }
    var model = "6.3 Astra"
    var effort = 2
    var changed: (() -> Void)?
    var generateTitle: ((String, String, String) async -> String?)?
    // Only windows created here can receive a title. Never re-title imported archives.
    private var pendingTitles: [UUID: UUID] = [:]
    private var titleTasks: [UUID: Task<Void, Never>] = [:]
    var liveReply: ((Request) -> ReplyStream)?
    private(set) var response = ReplyState()
    var progress: String { response.progress }
    private(set) var failure: String?

    func replace(with records: [ThreadRecord], model: String, restoring thread: UUID? = nil) {
        cancel()
        for task in titleTasks.values { task.cancel() }
        titleTasks.removeAll()
        pendingTitles.removeAll()
        self.model = model
        self.effort = 2
        let blank = ThreadRecord(title: "新聊天", messages: [])
        items = [blank] + records.filter { !$0.messages.isEmpty }
        selected = items.first { $0.id == thread && !$0.archived }?.id ?? blank.id
        changed?()
    }
    private let service: any ChatService
    private var task: Task<Void, Never>?
    private var generation: UUID?

    init(service: any ChatService = MockService(), fixture: String = "") {
        self.service = service
        let history = Samples.threads
        let initial = history.first { $0.title == fixture } ?? ThreadRecord(title: "新聊天", messages: [])
        items = [initial] + history.filter { $0.id != initial.id }
        selected = initial.id
    }

    func mergeMissing(_ records: [ThreadRecord]) -> Int {
        var ids = Set(items.map(\.id))
        let missing = records.filter { !$0.messages.isEmpty && ids.insert($0.id).inserted }
        items.append(contentsOf: missing)
        if !missing.isEmpty { changed?() }
        return missing.count
    }

    func draft(_ value: String) { items[index].draft = value }
    func quote(_ text: String?) { items[index].quote = text; changed?() }

    func select(_ id: UUID) {
        guard items.contains(where: { $0.id == id }), id != selected else { return }
        cancel()
        selected = id
        changed?()
    }

    func assignProject(_ key: String?, to id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].projectKey = key
        changed?()
    }
    func newChat(project: String? = nil) {
        cancel()
        items.removeAll { $0.messages.isEmpty && $0.draft.isEmpty }
        let next = ThreadRecord(title: "新聊天", messages: [], projectKey: project)
        items.insert(next, at: 0)
        selected = next.id
        changed?()
    }

    func togglePin(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].pinned.toggle()
        changed?()
    }

    func rename(_ id: UUID, to title: String) {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let i = items.firstIndex(where: { $0.id == id }) else { return }
        cancelTitle(id)
        items[i].title = name
        changed?()
    }

    func toggleArchive(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].archived.toggle()
        if selected == id && items[i].archived { newChat() } else { changed?() }
    }

    func deleteThread(_ id: UUID) {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        cancelTitle(id)
        items.remove(at: i)
        if selected == id { newChat() } else { changed?() }
    }

    func send(_ raw: String, attachment: ChatAttachment? = nil, imageDemo: Bool = false) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = trimmed.isEmpty ? attachment?.prompt ?? "" : trimmed
        guard !active, !value.isEmpty || current.quote?.isEmpty == false else { return }
        let preview = imageDemo || value == ImageDemo.command
        let i = index
        if items[i].messages.isEmpty {
            items[i].title = String((value.isEmpty ? current.quote ?? "" : value).prefix(22))
            if generateTitle != nil && value != SearchDemo.command && !preview {
                pendingTitles[selected] = UUID()
            }
        } else if titleTasks[selected] == nil {
            pendingTitles[selected] = nil
        }
        var message = Message(.user, value, quote: items[i].quote)
        if preview { message.imageDemo = true }
        message.attachment = attachment
        let sent = Date()
        message.sentAt = sent
        items[i].updatedAt = sent
        items[i].archived = false
        items[i].messages.append(message)
        items[i].draft = ""
        items[i].quote = nil
        let updated = items.remove(at: i)
        items.insert(updated, at: 0)
        generate()
    }

    private func fork(through end: Int) {
        let source = current
        let branch = Branch(parent: source.id, title: source.title, count: end)
        let copy = ThreadRecord(title: "分支 · " + source.title,
                                messages: Array(source.messages.prefix(end)), projectKey: source.projectKey, branch: branch)
        items.insert(copy, at: 0)
        selected = copy.id
        phase = .idle
        failure = nil
        response = ReplyState()
    }

    func branch(at answer: UUID) {
        guard !active, let i = current.messages.firstIndex(where: { $0.id == answer && $0.author == .assistant })
        else { return }
        fork(through: i + 1)
        changed?()
    }

    func retry(at answer: UUID? = nil, search: Bool = false) {
        let rows = current.messages
        guard !active, !rows.isEmpty else { return }
        let end: Int
        if let answer {
            guard let i = rows.firstIndex(where: { $0.id == answer && $0.author == .assistant }) else { return }
            end = i
        } else {
            end = rows.last?.author == .assistant ? rows.count - 1 : rows.count
        }
        guard end > 0, rows[end - 1].author == .user else { return }
        // Retrying an older response must never erase the subsequent turns.
        if end + 1 < rows.count || end < (current.branch?.count ?? 0) {
            fork(through: end)
        } else if end < rows.count {
            items[index].messages.removeLast()
        }
        items[index].updatedAt = Date()
        generate(search: search)
    }

    private func cancelTitle(_ id: UUID) {
        pendingTitles[id] = nil
        titleTasks.removeValue(forKey: id)?.cancel()
    }

    private func titleFirstExchange(model: String) {
        let id = selected
        guard let generateTitle, let token = pendingTitles[id], titleTasks[id] == nil,
            current.messages.count == 2, current.messages[0].author == .user,
            current.messages[1].author == .assistant
        else { return }
        let user = String(current.messages[0].text.prefix(1600))
        let reply = String(current.messages[1].text.prefix(1600))
        titleTasks[id] = Task { [weak self] in
            let value = await generateTitle(model, user, reply)
            guard !Task.isCancelled, let self, self.pendingTitles[id] == token else { return }
            self.pendingTitles[id] = nil
            self.titleTasks[id] = nil
            guard let name = value?.trimmingCharacters(in: .whitespacesAndNewlines),
                !name.isEmpty, name.count <= 48, !name.contains(where: { $0.isNewline }),
                let i = self.items.firstIndex(where: { $0.id == id })
            else { return }
            self.items[i].title = name
            self.changed?()
        }
    }

    private func generate(search: Bool = false) {
        let request = Request(history: current.messages, model: model, effort: effort, searchOnce: search)
        let id = UUID()
        generation = id
        phase = .waiting
        response = ReplyState()
        failure = nil
        let stream: ReplyStream
        if request.history.last?.imageDemo == true {
            stream = ImageDemo.stream()
        } else if request.history.last?.text == SearchDemo.command {
            stream = SearchDemo.stream()
        } else {
            stream = liveReply?(request) ?? service.reply(to: request)
        }
        task = Task { [weak self] in
            do {
                for try await piece in stream {
                    guard let self, self.generation == id else { return }
                    let i = self.index
                    let starting = !self.response.writing
                    self.response.apply(piece, to: &self.items[i].messages)
                    if starting && self.response.writing {
                        let last = self.items[i].messages.count - 1
                        self.items[i].messages[last].modelID = request.model
                        self.items[i].messages[last].sentAt = Date()
                    }
                    self.phase = self.response.writing ? .writing : .waiting
                    self.changed?()
                }
                guard let self, self.generation == id else { return }
                self.phase = self.phase == .waiting ? .failed : .idle
                if self.phase == .idle { self.titleFirstExchange(model: request.model) }
            } catch {
                guard let self, self.generation == id else { return }
                self.failure = self.liveReply == nil ? nil : error.localizedDescription
                self.phase = .failed
            }
            self?.generation = nil
            self?.changed?()
        }
        changed?()
    }

    private func cancel() {
        generation = nil
        response = ReplyState()
        task?.cancel()
        task = nil
        phase = .idle
    }
    func stop() { cancel(); changed?() }
    deinit {
        task?.cancel()
        for job in titleTasks.values { job.cancel() }
    }
}

enum DrawerGesture {
    static func travel(width: CGFloat, start: CGFloat, opening: Bool) -> CGFloat {
        // Reserve enough travel to cancel a short pull even when starting near the far side.
        let available = opening ? width - start : start
        return max(44, min(width * 0.68, available - 12))
    }

    static func reveal(_ progress: CGFloat) -> CGFloat {
        let t = min(1, max(0, (progress - 0.26) / 0.22))
        return t * t * (3 - 2 * t)
    }

    static func settle(progress: CGFloat, velocity: CGFloat, wasOpen: Bool, cancelled: Bool) -> Bool {
        if cancelled { return wasOpen }
        if abs(velocity) > 450 { return velocity > 0 }
        return progress >= 0.5
    }
}
