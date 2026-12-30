import Foundation

extension ChatPresentation {
    static func elapsedLabel(_ seconds: Int) -> String {
        seconds < 60 ? "\(seconds)s" : "\(seconds / 60)m \(seconds % 60)s"
    }
}

/// This local preview has no provider or image payload. Never estimate live model progress.
enum ImageDemo {
    static let command = "/image-demo"
    static let prompt = "生成一张图像，画一只在写代码的小黑猫。"
    static let duration = 10.0
    static let intro = "我来画一只趁你不在，偷偷给小窝改代码的小黑猫。"
    static let caption = "《被抓包的小黑猫》🐈‍⬛\n\n“你听我解释，我真的只改了一行代码……”"

    static func stream() -> ReplyStream {
        ReplyStream { stream in
            let task = Task {
                do {
                    try await Task.sleep(for: .milliseconds(550))
                    for n in stride(from: 2, through: intro.count + 1, by: 2) {
                        stream.yield(ReplyEvent(type: "activity", text: String(intro.prefix(n)), demo: true))
                        try await Task.sleep(for: .milliseconds(55))
                    }
                    try await Task.sleep(for: .milliseconds(450))
                    stream.yield(ReplyEvent(type: "activity", text: intro, demo: true, imagePreview: true))
                    try await Task.sleep(for: .seconds(duration))
                    var rest = caption[...]
                    while !rest.isEmpty {
                        let chunk = rest.prefix(2)
                        stream.yield(ReplyEvent(type: "delta", text: String(chunk)))
                        rest = rest.dropFirst(chunk.count)
                        try await Task.sleep(for: .milliseconds(50))
                    }
                    stream.finish()
                } catch { stream.finish(throwing: error) }
            }
            stream.onTermination = { _ in task.cancel() }
        }
    }
}
