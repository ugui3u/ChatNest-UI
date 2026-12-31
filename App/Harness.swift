import Foundation
#if canImport(UIKit)
import UIKit

@MainActor private final class StreamGrant {
    private var token = UIBackgroundTaskIdentifier.invalid
    init() {
        token = UIApplication.shared.beginBackgroundTask(withName: "接收回复") { [weak self] in self?.end() }
    }
    func end() {
        guard token != .invalid else { return }
        let current = token
        token = .invalid
        UIApplication.shared.endBackgroundTask(current)
    }
}
#endif

struct HarnessError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

struct HarnessModel: Codable, Sendable, Equatable {
    let id: String
    let search: Bool
    let adjustable: Bool
    var gatewayMemory: Bool? = nil
    var autoTitle: Bool? = nil
    var resumable: Bool? = nil
    var attachments: Bool? = nil
    var imageGeneration: Bool? = nil
    var cloudPreferences: Bool? = nil
    var cloudVoice: Bool? = nil
    var savedMemories: Bool? = nil
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

struct HarnessConnection: Sendable {
    let endpoint: URL
    let token: String
    var models: [HarnessModel] = []
    var search = false
    private static let session = URLSession(configuration: .ephemeral, delegate: NoRedirects(), delegateQueue: nil)
    private struct Config: Decodable { let models: [HarnessModel] }

    init(address: String, token: String) throws {
        guard let url = URL(string: address.trimmingCharacters(in: .whitespacesAndNewlines)),
            let host = url.host, !host.isEmpty, url.user == nil, url.password == nil,
            url.query == nil, url.fragment == nil, url.path.isEmpty || url.path == "/" || (url.scheme == "https" && url.path == "/chatnest"),
            url.scheme == "https" || (url.scheme == "http" && ["127.0.0.1", "localhost"].contains(host))
        else { throw HarnessError("请填写 HTTPS 服务地址或本机回环地址。") }
        endpoint = url
        self.token = token.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private func request(_ path: String, data: Data) -> URLRequest {
        var r = URLRequest(url: endpoint.appending(path: "api/" + path))
        r.httpMethod = "POST"
        r.httpBody = data
        r.timeoutInterval = path == "config" ? 10 : 185
        r.setValue("1", forHTTPHeaderField: "X-ChatNest")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !token.isEmpty { r.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
        return r
    }
    private func validate(_ response: URLResponse) throws {
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: return
        case 401, 403: throw HarnessError("服务拒绝访问，请检查令牌。")
        case 413: throw HarnessError("会话过长，请新建聊天。")
        case 429: throw HarnessError("服务繁忙，请稍后重试。")
        default: throw HarnessError("模型服务不可用，请检查地址。")
        }
    }
    func usage(calls: Bool = false, receipt: UUID? = nil) async throws -> [UsageRow] {
        struct Response: Decodable { let rows: [UsageRow] }
        let payload = receipt.map { ["purpose": "replyUsage", "receipt": $0.uuidString] }
            ?? ["purpose": calls ? "usageCalls" : "usage"]
        var req = request("chat", data: try JSONEncoder().encode(payload))
        req.timeoutInterval = 12
        let (data, response) = try await Self.session.data(for: req)
        try validate(response)
        return try JSONDecoder().decode(Response.self, from: data).rows
    }

    func savedNotes() async throws -> [String] {
        struct Response: Decodable { let memories: [String] }
        var req = request("chat", data: try JSONEncoder().encode(["purpose":"savedMemories"]))
        req.timeoutInterval = 12
        let (data, response) = try await Self.session.data(for: req)
        try validate(response)
        return try JSONDecoder().decode(Response.self, from: data).memories
    }
    func cloud(_ command: PreferenceCommand) async throws -> PreferenceResult {
        var req = request("chat", data: try JSONEncoder().encode(command))
        req.timeoutInterval = 15
        let (data, response) = try await Self.session.data(for: req)
        if let http = response as? HTTPURLResponse {
            if http.statusCode == 409 { throw HarnessError("其他设备已修改偏好，请选择保留哪个版本。") }
            if http.statusCode == 400 { throw HarnessError("请检查名称、长度和版本。") }
        }
        try validate(response)
        return try JSONDecoder().decode(PreferenceResult.self, from: data)
    }
    func voiceSocket() throws -> URLSessionWebSocketTask {
        guard endpoint.scheme == "https", !token.isEmpty, models.first?.cloudVoice == true,
              var address = URLComponents(url: endpoint.appending(path: "api/voice"), resolvingAgainstBaseURL: false)
        else { throw HarnessError("请先连接已开启云端听写的小窝服务。") }
        address.scheme = "wss"
        guard let url = address.url else { throw HarnessError("听写地址无效。") }
        return Self.session.webSocketTask(with: url)
    }
    func checked() async throws -> HarnessConnection {
        let (data, response) = try await Self.session.data(for: request("config", data: Data("{}".utf8)))
        try validate(response)
        var checked = self
        checked.models = try JSONDecoder().decode(Config.self, from: data).models
        guard !checked.models.isEmpty else { throw HarnessError("服务没有可用模型。") }
        return checked
    }

    func title(model: String, user: String, assistant: String) async -> String? {
        struct Result: Decodable { let title: String }
        do {
            let info = models.first { $0.id == model }
            if info?.autoTitle != true {
                // Older USB pairings cache the original model list without feature flags.
                guard info?.gatewayMemory == true,
                    try await checked().models.first(where: { $0.id == model })?.autoTitle == true
                else { return nil }
            }
            try Task.checkCancellation()
            let body = ["purpose": "title", "model": model, "user": user, "assistant": assistant]
            var req = request("chat", data: try JSONEncoder().encode(body))
            req.timeoutInterval = 20
            let (data, response) = try await Self.session.data(for: req)
            try validate(response)
            return try JSONDecoder().decode(Result.self, from: data).title
        } catch { return nil }
    }

    struct Row: Encodable {
        var role: String
        var text: String
        var quote: String?
        var attachment: ChatAttachment?
        init(_ message: Message) {
            role = message.author == .user ? "user" : "assistant"
            text = message.text.isEmpty && message.quote != nil ? "请解释这段引用。" : message.text
            quote = message.quote
            attachment = message.author == .user ? message.attachment : nil
        }
    }
    struct Profile: Encodable {
        var nickname: String
        var name: String
        var instructions: String
        var tone: String
        var sliders: [Int]?
    }
    struct Payload: Encodable {
        var projectKey: String?
        var preferenceThread: UUID?
        var streamId: UUID?
        var conversation: UUID?
        var mode: String
        var model: String
        var effort: Int
        var search: Bool
        var activity = true
        var imageGeneration = false
        var messages: [Row]
        var notes: [String]
        var profile: Profile
    }
    func reply(
        _ input: Request, preferences: LocalPreferences, thread: UUID, kernel: String? = nil, project: String? = nil
    ) -> ReplyStream {
        let prefs = preferences.behavior
        let profile = Profile(
            nickname: preferences.nickname, name: kernel ?? "ChatNest",
            instructions: kernel == nil ? prefs.chat : [prefs.chat,prefs.kernel].filter { !$0.isEmpty }.joined(separator:"\n\n"), tone: kernel == nil ? prefs.tone : "默认",
            sliders: kernel == nil ? [prefs.warmth, prefs.enthusiasm, prefs.lists, prefs.emoji].map { Int($0) } : nil)
        let config = models.first { $0.id == input.model }
        let gateway = config?.gatewayMemory == true
        let streamID = config?.resumable == true ? UUID() : nil
        let body = Payload(
            projectKey: project,
            preferenceThread: config?.cloudPreferences == true ? thread : nil,
            streamId: streamID, conversation: gateway ? thread : nil,
            mode: kernel == nil ? "chat" : "kernel", model: input.model, effort: input.effort,
            search: input.searchOnce || search, imageGeneration: kernel == nil,
            messages: input.history.filter {
                $0.activity?.demo != true && $0.imageDemo != true &&
                    !($0.author == .user && $0.text == SearchDemo.command)
            }.suffix(gateway ? input.history.count : 60).map(Row.init),
            notes: preferences.enabled ? preferences.notes.filter { !$0.health }.prefix(100).map(\.text) : [],
            profile: profile)
        return AsyncThrowingStream { stream in
            let task = Task {
                #if canImport(UIKit)
                let grant = await StreamGrant()
                defer { Task { @MainActor in grant.end() } }
                #endif
                var cursor = 0
                var attempts = 0
                do {
                    var payload = body
                    var remaining = 3_400_000
                    for index in payload.messages.indices.reversed() {
                        guard let file = payload.messages[index].attachment else { continue }
                        let size = file.photo?.utf8.count ?? file.text?.utf8.count ?? 0
                        if size > remaining || config?.attachments != true {
                            if index == payload.messages.count - 1 { throw HarnessError("此模型不支持该附件。") }
                            payload.messages[index].attachment = nil
                            payload.messages[index].text += "（历史附件未重发）"
                        } else { remaining -= size }
                    }
                    let encoder = JSONEncoder()
                    encoder.outputFormatting = .withoutEscapingSlashes
                    var data = try encoder.encode(payload)
                    while !Task.isCancelled {
                        do {
                            let (bytes, response) = try await Self.session.bytes(for: request("chat", data: data))
                            if attempts > 0, (response as? HTTPURLResponse)?.statusCode == 404 {
                                throw HarnessError("续传记录已过期，已保留收到的内容。")
                            }
                            try validate(response)
                            for try await line in bytes.lines {
                                try Task.checkCancellation()
                                let event = try JSONDecoder().decode(ReplyEvent.self, from: Data(line.utf8))
                                cursor += 1
                                switch event.type {
                                case "usageReceipt", "image", "delta", "status", "activity", "clearActivity", "annotated": stream.yield(event)
                                case "error": throw HarnessError(event.text ?? "生成失败")
                                case "done": stream.finish(); return
                                default: continue
                                }
                            }
                        } catch let error as HarnessError { throw error }
                        catch { try Task.checkCancellation() }
                        guard let streamID, attempts < 12 else { throw HarnessError("连接中断，请检查网络。") }
                        attempts += 1
                        if attempts == 1 { stream.yield(ReplyEvent(type: "status", text: "正在恢复连接")) }
                        try await Task.sleep(for: .milliseconds(min(5000, attempts * 600)))
                        data = try JSONSerialization.data(withJSONObject: [
                            "purpose": "resume", "streamId": streamID.uuidString, "cursor": cursor
                        ])
                    }
                } catch {
                    stream.finish(throwing: (error as? HarnessError) ?? HarnessError("连接失败，请检查模型服务。"))
                }
            }
            stream.onTermination = { reason in
                task.cancel()
                guard case .cancelled = reason, let streamID else { return }
                Task {
                    let data = try JSONEncoder().encode(["purpose":"cancel", "streamId":streamID.uuidString])
                    _ = try? await Self.session.data(for: request("chat", data: data))
                }
            }
        }
    }
}

#if CHATNEST_PRIVATE
import Security

/// A local development build can be paired over USB without embedding a credential in the app.
enum DeviceService {
    private struct Pairing: Codable {
        let address: String
        let token: String
        let models: [HarnessModel]
        func connection() -> HarnessConnection? {
            guard token.utf8.count >= 24,
                  models.first?.gatewayMemory == true,
                  var connection = try? HarnessConnection(address: address, token: token),
                  connection.endpoint.scheme == "https" else { return nil }
            connection.models = models
            return connection
        }
    }
    private static let disabled = "nest.private.disabled"
    private static var key: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "ChatNest") + ".gateway",
         kSecAttrAccount as String: "private"]
    }
    static func saved() -> HarnessConnection? {
        var query = key
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return (try? JSONDecoder().decode(Pairing.self, from: data))?.connection()
    }
    static func record(_ status: String) {
        try? Data(status.utf8).write(to: URL.cachesDirectory.appending(path: "gateway-status.txt"), options: .atomic)
    }
    static func refreshModels(_ config: HarnessConnection) {
        guard config.models.first?.gatewayMemory == true, let paired = saved(),
              paired.endpoint == config.endpoint, paired.token == config.token,
              paired.models != config.models else { return }
        let pairing = Pairing(address: paired.endpoint.absoluteString, token: paired.token, models: config.models)
        guard let data = try? JSONEncoder().encode(pairing) else { return }
        SecItemUpdate(key as CFDictionary, [kSecValueData as String: data] as CFDictionary)
    }
    static func restore() -> HarnessConnection? {
        let incoming = URL.cachesDirectory.appending(path: "gateway-pairing.json")
        if let data = try? Data(contentsOf: incoming) {
            defer { try? FileManager.default.removeItem(at: incoming) }
            guard let pairing = try? JSONDecoder().decode(Pairing.self, from: data),
                  let connection = pairing.connection() else { record("invalid"); return nil }
            let attrs = [kSecValueData as String: data,
                         kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly] as [String: Any]
            var status = SecItemUpdate(key as CFDictionary, attrs as CFDictionary)
            if status == errSecItemNotFound {
                status = SecItemAdd(key.merging(attrs) { _, new in new } as CFDictionary, nil)
            }
            guard status == errSecSuccess, saved()?.token == connection.token else {
                record("keychain-error")
                return nil
            }
            return connection
        }
        return UserDefaults.standard.bool(forKey: disabled) ? nil : saved()
    }
    static func setActive(_ server: HarnessConnection?) -> Bool {
        let paired = saved()
        let active = server != nil && server?.endpoint == paired?.endpoint && server?.token == paired?.token
        UserDefaults.standard.set(!active, forKey: disabled)
        return active
    }
}
#endif
