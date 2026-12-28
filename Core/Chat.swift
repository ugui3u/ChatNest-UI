import Foundation

struct Message: Identifiable, Equatable, Sendable {
    enum Author: Sendable { case user, assistant }
    let id = UUID()
    let author: Author
    var text: String
    var quote: String?
    init(_ author: Author, _ text: String, quote: String? = nil) {
        self.author = author
        self.text = text
        self.quote = quote
    }
}

struct ThreadRecord: Identifiable {
    let id = UUID()
    var title: String
    var messages: [Message]
    var pinned = false
    var assistantSummary: String?
    var updatedAt = Date()
    var archived = false
    var draft = ""
    var quote: String?
}

struct Request: Sendable {
    let history: [Message]
    let model: String
    let effort: Int
}

protocol ChatService: Sendable {
    func reply(to request: Request) -> AsyncThrowingStream<String, Error>
}

struct MockService: ChatService {
    enum Failure: Error { case offline }
    var delay: UInt64 = 550
    var step: UInt64 = 65
    func reply(to request: Request) -> AsyncThrowingStream<String, Error> {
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
                        stream.yield(String(part))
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

    func draft(_ value: String) { items[index].draft = value }
    func quote(_ text: String?) { items[index].quote = text; changed?() }

    func select(_ id: UUID) {
        guard items.contains(where: { $0.id == id }), id != selected else { return }
        cancel()
        selected = id
        changed?()
    }

    func newChat() {
        cancel()
        items.removeAll { $0.messages.isEmpty && $0.draft.isEmpty }
        let next = ThreadRecord(title: "新聊天", messages: [])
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
        items.remove(at: i)
        if selected == id { newChat() } else { changed?() }
    }

    func send(_ raw: String) {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !active, !value.isEmpty else { return }
        let i = index
        if items[i].messages.isEmpty { items[i].title = String(value.prefix(22)) }
        let message = Message(.user, value, quote: items[i].quote)
        items[i].updatedAt = Date()
        items[i].archived = false
        items[i].messages.append(message)
        items[i].draft = ""
        items[i].quote = nil
        let updated = items.remove(at: i)
        items.insert(updated, at: 0)
        generate()
    }

    func retry() {
        guard !active, !current.messages.isEmpty else { return }
        if current.messages.last?.author == .assistant { items[index].messages.removeLast() }
        guard current.messages.last?.author == .user else { return }
        generate()
    }

    private func generate() {
        let request = Request(history: current.messages, model: model, effort: effort)
        let id = UUID()
        generation = id
        phase = .waiting
        let stream = service.reply(to: request)
        task = Task { [weak self] in
            do {
                for try await piece in stream {
                    guard let self, self.generation == id else { return }
                    if piece.isEmpty { continue }
                    let i = self.index
                    if self.phase == .waiting {
                        self.items[i].messages.append(Message(.assistant, ""))
                        self.phase = .writing
                    }
                    let j = self.items[i].messages.count - 1
                    self.items[i].messages[j].text += piece
                    self.changed?()
                }
                guard let self, self.generation == id else { return }
                self.phase = self.phase == .waiting ? .failed : .idle
            } catch {
                guard let self, self.generation == id else { return }
                self.phase = .failed
            }
            self?.generation = nil
            self?.changed?()
        }
        changed?()
    }

    private func cancel() {
        generation = nil
        task?.cancel()
        task = nil
        phase = .idle
    }
    func stop() { cancel(); changed?() }
    deinit { task?.cancel() }
}

enum DrawerGesture {
    static func settle(progress: CGFloat, velocity: CGFloat, wasOpen: Bool, cancelled: Bool) -> Bool {
        if cancelled { return wasOpen }
        if abs(velocity) > 450 { return velocity > 0 }
        return progress >= 0.5
    }
}
