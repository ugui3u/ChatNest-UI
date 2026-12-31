import Foundation

struct SearchRecord: Codable, Equatable, Sendable {
    var text = ""
    var sites: [String] = []
    var searching = false
    var seconds: Int?
    var demo: Bool?
    var imagePreview: Bool?
    var generatingImage: Bool?
}

struct ReplyEvent: Decodable, Sendable {
    var type: String
    var receipt: UUID?
    var photo: String?
    var text: String?
    var sites: [String]?
    var searching: Bool?
    var reset: Bool?
    var demo: Bool?
    var imagePreview: Bool?
    var generatingImage: Bool?
}

typealias ReplyStream = AsyncThrowingStream<ReplyEvent, Error>

/// One ordered stream for both the transcript and Kernel. Only final text goes back into history.
struct ReplyState {
    private let start = ProcessInfo.processInfo.systemUptime
    var progress = "正在思考"
    var pending: SearchRecord?
    var writing = false
    private var receipt: UUID?

    mutating func apply(_ event: ReplyEvent, to messages: inout [Message]) {
        let text = event.text ?? ""
        switch event.type {
        case "usageReceipt":
            receipt = event.receipt
            if writing { messages[messages.count - 1].usageReceipt = receipt }
        case "status":
            progress = text
        case "clearActivity":
            pending = nil
        case "activity":
            if event.reset == true && writing {
                messages.removeLast()
                writing = false
            }
            var next = SearchRecord(
                text: text, sites: event.sites ?? [], searching: event.searching == true,
                demo: event.demo, imagePreview: event.imagePreview, generatingImage: event.generatingImage)
            if writing {
                next.seconds = messages.last?.activity?.seconds ?? elapsed
                messages[messages.count - 1].activity = next
            } else {
                pending = next
            }
        case "delta", "annotated", "image":
            guard !text.isEmpty else { return }
            if !writing {
                var message = Message(.assistant, "")
                let seconds = elapsed
                pending?.seconds = seconds
                message.activity = pending
                message.usageReceipt = receipt
                pending = nil
                messages.append(message)
                writing = true
            }
            let i = messages.count - 1
            if event.type == "image", let photo = event.photo, photo.hasPrefix("data:image/jpeg;base64,/9j/") {
                messages[i].attachment = ChatAttachment(name: "生成图像.jpg", photo: photo)
            }
            if event.type == "annotated" { messages[i].text = text } else { messages[i].text += text }
        default: break
        }
    }

    private var elapsed: Int { max(1, Int((ProcessInfo.processInfo.systemUptime - start).rounded())) }
}

enum SearchDemo {
    static let command = "/search-demo"
    static let sites = """
        nasa.gov esa.int skyandtelescope.org space.com earthsky.org timeanddate.com
        jpl.nasa.gov rmg.co.uk science.nasa.gov noirlab.edu iau.org eso.org
        hubblesite.org webb.nasa.gov starwalk.space heavens-above.com aavso.org spaceweather.com
        """.split(whereSeparator: { $0.isWhitespace }).map { "https://" + $0 + "/" }
    static let intro = "好呀，先帮你找找今晚抬头就能认出的星星，再看看怎么用它们辨方向。"
    static let body = """
        晴天的话，可以先找北斗七星。它像一把大勺子，认出勺口那两颗星，就有方向了。

        ### 怎么找到北极星？

        沿着勺口两颗星的连线往外延伸大约五倍，就能找到北极星。 ([nasa.gov](https://science.nasa.gov/solar-system/skywatching/what-is-the-north-star-and-how-do-you-find-it/))

        北极星不像其他星星那样明显移动，很适合用来辨认北方。
        """
    static func stream() -> ReplyStream {
        ReplyStream { stream in
            let worker = Task {
                do {
                    try await Task.sleep(for: .milliseconds(850))
                    for n in stride(from: 2, through: intro.count + 1, by: 2) {
                        stream.yield(ReplyEvent(type: "activity", text: String(intro.prefix(n)), demo: true))
                        try await Task.sleep(for: .milliseconds(65))
                    }
                    for (n, delay) in [(0, 600), (6, 2700), (18, 1400)] {
                        stream.yield(
                            ReplyEvent(
                                type: "activity", text: intro, sites: Array(sites.prefix(n)), searching: true,
                                demo: true))
                        try await Task.sleep(for: .milliseconds(delay))
                    }
                    var rest = body[...]
                    while !rest.isEmpty {
                        let chunk = rest.hasPrefix("([") ? rest.prefix(while: { !$0.isNewline }) : rest.prefix(2)
                        stream.yield(ReplyEvent(type: "delta", text: String(chunk)))
                        rest = rest.dropFirst(chunk.count)
                        try await Task.sleep(for: .milliseconds(62))
                    }
                    stream.finish()
                } catch { stream.finish(throwing: error) }
            }
            stream.onTermination = { _ in worker.cancel() }
        }
    }
}
