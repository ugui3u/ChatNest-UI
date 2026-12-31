import Foundation
import CryptoKit
#if CHATNEST_PRIVATE
import UIKit
#endif

// Early imports preserved the message UUIDs but omitted timestamps and model IDs.
// Enrich only the displayed page. Session archives and model requests stay intact.
struct ImportedMessageDetails {
    private struct Entry: Decodable {
        let sentAt: Date
        let modelID: String?
    }
    private let entries: [String: Entry]

    init(data: Data? = nil) {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        entries = data.flatMap { try? decoder.decode([String: Entry].self, from: $0) } ?? [:]
    }

    static func local() -> Self {
        #if CHATNEST_PRIVATE
        let file = URL.applicationSupportDirectory.appending(path: "ImportedMessageDetails.json")
        return Self(data: try? Data(contentsOf: file))
        #else
        return Self()
        #endif
    }

    func display(_ message: Message) -> Message {
        guard !entries.isEmpty, let entry = entries[message.id.uuidString] else { return message }
        var result = message
        if result.sentAt == nil { result.sentAt = entry.sentAt }
        if result.author == .assistant && result.modelID == nil { result.modelID = entry.modelID }
        return result
    }
}

struct SessionArchive: Codable, Equatable {
    var chats: [ThreadRecord]
    var kernel: [Message]
    var model: String
    var followsDefaultModel: Bool?
}

enum SessionBackup {
    static func folder(_ file: URL) -> URL {
        file.deletingLastPathComponent().appending(path: "Backups/" + file.deletingPathExtension().lastPathComponent)
    }
    static func list(_ file: URL) -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder(file), includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.sorted { $0.lastPathComponent > $1.lastPathComponent }
    }
    static func snapshot(_ file: URL, now: Date = Date()) throws {
        let manager = FileManager.default
        let name = now.formatted(.iso8601.year().month().day()) + ".json"
        let target = folder(file).appending(path: name)
        guard !manager.fileExists(atPath: target.path), manager.fileExists(atPath: file.path) else { return }
        try manager.createDirectory(at: folder(file), withIntermediateDirectories: true)
        // Only called for a previously decoded or atomically saved session.
        let temp = folder(file).appending(path: UUID().uuidString)
        defer { try? manager.removeItem(at: temp) }
        try manager.copyItem(at: file, to: temp)
        try manager.moveItem(at: temp, to: target)
        for old in list(file).dropFirst(3) { try manager.removeItem(at: old) }
    }

    static func bookmarkKey(_ file: URL) -> String { "nest.folder." + file.lastPathComponent }
    static func writeCopy(_ data: Data, bookmark: Data, name: String) throws {
        var stale = false
        let folder = try URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &stale)
        guard !stale, folder.startAccessingSecurityScopedResource() else { throw CocoaError(.fileWriteNoPermission) }
        defer { folder.stopAccessingSecurityScopedResource() }
        let target = folder.appending(path: name)
        var issue: NSError?
        var failure: Error?
        NSFileCoordinator().coordinate(writingItemAt: target, options: .forReplacing, error: &issue) { url in
            do { try data.write(to: url, options: .atomic) } catch { failure = error }
        }
        if let error = failure ?? issue { throw error }
    }
    static func decode(_ data: Data) throws -> SessionArchive {
        let archive = try JSONDecoder().decode(SessionArchive.self, from: data)
        for messages in archive.chats.map(\.messages) + [archive.kernel] {
            guard Set(messages.map(\.id)).count == messages.count else { throw CocoaError(.fileReadCorruptFile) }
        }
        return archive
    }
}

extension Workspace {
    func stopKernel() {
        kernelTask?.cancel()
        kernelTask = nil
        thinking = false
        kernelError = nil
        saveChat?()
    }
    func clearKernel() {
        stopKernel()
        messages = []
        draft = ""
        pending = nil
        saveChat?()
    }
    func streamKernel() {
        kernelState = ReplyState()
        kernelError = nil
        saveChat?()
        let demo = messages.last?.text == SearchDemo.command
        guard let stream = demo ? SearchDemo.stream() : kernelReply?(messages) else { thinking = false; return }
        kernelTask = Task { [weak self] in
            do {
                for try await event in stream {
                    guard let self, !Task.isCancelled else { return }
                    kernelState.apply(event, to: &messages)
                }
            } catch {
                if !Task.isCancelled { self?.kernelError = error.localizedDescription }
            }
            guard let self, !Task.isCancelled else { return }
            thinking = false
            saveChat?()
        }
    }
}

extension ChatController {
    private func key(_ connection: HarnessConnection) -> String {
        "nest.session.v1." + connection.endpoint.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    }
    private func sessionFile(_ server: HarnessConnection) -> URL? {
        guard workspace.defaults != nil else { return nil }
        let id = SHA256.hash(data: Data(key(server).utf8)).map { String(format: "%02x", $0) }.joined()
        return URL.applicationSupportDirectory.appending(path: "Sessions").appending(path: id + ".json")
    }
    private func queueBackup(_ data: Data, file: URL) {
        let k = SessionBackup.bookmarkKey(file)
        guard let defaults = workspace.defaults, let bookmark = defaults.data(forKey:k),
              let suffix = defaults.string(forKey:k + ".id") else { return }
        let name = "ChatNest-" + suffix + ".json"
        workspace.backupQueue.async { [weak self] in
            guard UserDefaults.standard.data(forKey:k) == bookmark else { return }
            do { try SessionBackup.writeCopy(data, bookmark: bookmark, name: name) }
            catch {
                Task { @MainActor in
                    guard self?.workspace.sessionURL == file else { return }
                    self?.workspace.backupProblem = "自动备份失败，请重新选择文件夹并检查剩余空间。"
                }
            }
        }
    }
    func saveSession() {
        guard let file = workspace.sessionURL else { return }
        workspace.rememberThread(store.current)
        guard store.phase != .writing else { return }
        let archive = SessionArchive(
            chats: store.items.filter { !$0.messages.isEmpty }, kernel: workspace.messages, model: store.model,
            followsDefaultModel: followsDefaultModel)
        guard workspace.savedArchive != archive else { return }
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            do { try SessionBackup.snapshot(file) }
            catch { workspace.backupProblem = "未能更新本机备份，请检查可用空间。" }
            let encoder = JSONEncoder()
            encoder.outputFormatting = .withoutEscapingSlashes
            let data = try encoder.encode(archive)
            try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            workspace.savedArchive = archive
            if !store.active && !workspace.thinking && (!archive.chats.isEmpty || !archive.kernel.isEmpty) {
                queueBackup(data, file: file)
            }
        } catch {
            workspace.sessionURL = nil
            workspace.kernelError = "本机保存失败，请检查设备空间后重新连接。"
        }
    }
    // Refresh in place. Re-activating the service would reset the open chat and draft.
    @discardableResult
    func refreshModels(_ config: HarnessConnection) -> Bool {
        guard let first = config.models.first, let current = workspace.connection,
              current.endpoint == config.endpoint, current.token == config.token else { return false }
        let useDefault = usesDefaultModel || !config.models.contains(where: { $0.id == store.model })
        workspace.connection?.models = config.models
        if useDefault && store.model != first.id {
            followsDefaultModel = true
            store.model = first.id
            saveSession()
        }
        updateModel()
        return true
    }

    func configureHarness() {
        workspace.backupFolder = { [weak self] url in
            guard let self, let file = self.workspace.sessionURL, let defaults = self.workspace.defaults
            else { throw CocoaError(.fileWriteUnknown) }
            let k = SessionBackup.bookmarkKey(file)
            if let url {
                guard url.startAccessingSecurityScopedResource() else { throw CocoaError(.fileWriteNoPermission) }
                defer { url.stopAccessingSecurityScopedResource() }
                let bookmark = try url.bookmarkData(options: .minimalBookmark)
                let data = try Data(contentsOf:file)
                defaults.set(bookmark, forKey:k)
                defaults.set(UUID().uuidString, forKey:k + ".id")
                self.queueBackup(data, file:file)
            } else {
                defaults.removeObject(forKey:k)
                defaults.removeObject(forKey:k + ".id")
            }
            self.workspace.backupProblem = nil
            self.workspace.folderBackupEnabled = url != nil
        }
        workspace.restoreBackup = { [weak self] data in
            guard let self, self.workspace.sessionURL != nil, !self.store.active, !self.workspace.thinking
            else { throw HarnessError("请先连接服务并等待当前回复结束。") }
            let backup = try SessionBackup.decode(data)
            var added = 0
            if self.workspace.messages.isEmpty && !backup.kernel.isEmpty {
                self.workspace.messages = backup.kernel
                added += 1
                self.saveSession()
            }
            added += self.store.mergeMissing(backup.chats)
            guard self.workspace.sessionURL != nil else { throw HarnessError("保存失败，请检查可用空间。") }
            return added
        }
        workspace.canAttach = { [weak self] in
            guard let self else { return false }
            return self.workspace.connection?.models.first { $0.id == self.store.model }?.attachments == true
        }
        workspace.activate = { [weak self] connection in self?.activateHarness(connection) }
        workspace.saveChat = { [weak self] in self?.saveSession() }
        #if CHATNEST_PRIVATE
        if workspace.defaults != nil, let server = DeviceService.restore() {
            activateHarness(server)
            return
        }
        #endif
        // Restore explicitly enabled, token-free loopback sessions.
        if let defaults = workspace.defaults,
            let data = defaults.data(forKey: "nest.localModels"),
            let models = try? JSONDecoder().decode([HarnessModel].self, from: data), !models.isEmpty,
            var server = try? HarnessConnection(address: workspace.lastAddress, token: ""),
            server.endpoint.scheme == "http"
        {
            server.models = models
            activateHarness(server)
        }
    }

    #if CHATNEST_PRIVATE
    private func watchPairedModels(_ server: HarnessConnection) {
        pairedModelRefresh = Task { [weak self] in
            let foreground = NotificationCenter.default.notifications(named: UIApplication.willEnterForegroundNotification)
            let events = foreground.makeAsyncIterator()
            repeat {
                // The network can still be coming up after unlocking the phone.
                for attempt in 0...1 {
                    do {
                        if attempt > 0 { try await Task.sleep(for: .seconds(2)) }
                        let config = try await server.checked()
                        guard !Task.isCancelled, let self else { return }
                        if config.models != self.workspace.connection?.models {
                            guard self.refreshModels(config) else { return }
                        }
                        DeviceService.refreshModels(config)
                        let cloud = config.models.first?.cloudPreferences == true
                        if cloud { self.workspace.preferences.connect(config) }
                        let paired = config.models.contains { $0.gatewayMemory == true }
                        DeviceService.record(paired ? (cloud ? "connected" : "connected-legacy") : "unexpected")
                        break
                    } catch {
                        guard !Task.isCancelled else { return }
                        if attempt == 1 { DeviceService.record("unreachable") }
                    }
                }
            } while await events.next() != nil && !Task.isCancelled && self != nil
        }
    }
    #endif

    private func activateHarness(_ server: HarnessConnection?) {
        workspace.stopKernel()
        store.stop()
        workspace.draft = ""
        workspace.pending = nil
        workspace.sessionURL = nil
        workspace.backupProblem = nil
        workspace.savedArchive = nil
        workspace.folderBackupEnabled = false
        workspace.connection = server
        #if CHATNEST_PRIVATE
        pairedModelRefresh?.cancel()
        if workspace.defaults != nil, DeviceService.setActive(server), let server {
            watchPairedModels(server)
        }
        #endif
        workspace.defaults?.removeObject(forKey: "nest.localModels")
        workspace.dictation?.cancel()
        workspace.preferences.cloud = nil
        workspace.preferences = PreferenceStore(defaults: workspace.defaults, scope: server.map(key))
        if let server, server.models.first?.cloudPreferences == true { workspace.preferences.connect(server) }
        recentSearches = []
        if let server, let first = server.models.first {
            workspace.defaults?.set(server.endpoint.absoluteString, forKey: "nest.host")
            if server.endpoint.scheme == "http", server.token.isEmpty {
                workspace.defaults?.set(try? JSONEncoder().encode(server.models), forKey: "nest.localModels")
            }
            var saved: SessionArchive?
            if let file = sessionFile(server) {
                do {
                    if FileManager.default.fileExists(atPath: file.path) {
                        saved = try JSONDecoder().decode(SessionArchive.self, from: Data(contentsOf: file))
                    }
                    workspace.sessionURL = file
                    workspace.folderBackupEnabled = workspace.defaults?.data(forKey: SessionBackup.bookmarkKey(file)) != nil
                } catch {
                    workspace.kernelError = "未能读取历史会话，已暂停保存以保护原文件。"
                }
            }
            workspace.messages = saved?.kernel ?? []
            store.generateTitle = { [weak self] model, user, reply in
                guard let client = self?.workspace.connection else { return nil }
                return await client.title(model: model, user: user, assistant: reply)
            }
            store.liveReply = { [weak self] input in
                guard let self, let client = self.workspace.connection else {
                    return AsyncThrowingStream { $0.finish(throwing: HarnessError("已断开连接")) }
                }
                let prefs = self.workspace.preferences.value
                if self.workspace.preferences.cloud != nil && (prefs.pendingCloud == true || self.workspace.preferences.conflict != nil) {
                    return AsyncThrowingStream { $0.finish(throwing: HarnessError("设置尚未同步，请同步后重试。")) }
                }
                return client.reply(input, preferences: prefs, thread: self.store.selected, project: self.store.current.projectKey)
            }
            workspace.kernelReply = { [weak self] messages in
                guard let self, let client = self.workspace.connection else {
                    return AsyncThrowingStream { $0.finish(throwing: HarnessError("已断开连接")) }
                }
                if self.workspace.preferences.cloud != nil && (self.workspace.preferences.value.pendingCloud == true || self.workspace.preferences.conflict != nil) {
                    return AsyncThrowingStream { $0.finish(throwing: HarnessError("设置尚未同步，请同步后重试。")) }
                }
                let input = Request(history: messages, model: self.store.model, effort: self.store.effort)
                return client.reply(
                    input, preferences: self.workspace.preferences.value,
                    thread: messages.first?.id ?? UUID(), kernel: self.workspace.name
                )
            }
            let selected = server.models.first { $0.id == saved?.model }
            followsDefaultModel = selected == nil ? nil : saved?.followsDefaultModel
            let initial = followsDefaultModel == true ? first : (selected ?? first)
            let chats = saved?.chats ?? []
            let restored = workspace.previousThread(in: chats)
            if workspace.general.start != .last { workspace.rememberHub(nil) }
            store.replace(with: chats, model: initial.id, restoring: restored)
        } else {
            store.generateTitle = nil
            followsDefaultModel = nil
            store.liveReply = nil
            workspace.kernelReply = nil
            workspace.messages = Samples.kernel
            store.replace(with: Samples.threads, model: "6.3 Astra")
        }
        updateModel()
    }
}
