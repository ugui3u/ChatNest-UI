import SwiftUI

struct ResponsePreferences: Codable, Equatable {
    static let tones = ["默认", "专业可靠", "亲和友善", "直言不讳", "天马行空", "高效务实", "吐槽达人"]
    var chat = "请用中文回答，先给我一个简短的结论，再说明原因。\n\n介绍星座时，可以举一个容易在夜空里找到的例子。"
    var kernel = "帮我整理观星计划时，先确认日期、地点和天气。\n\n把需要带的东西列出来，提醒我检查电池和保暖衣物。"
    var tone = "亲和友善"
    var warmth = 2.0
    var enthusiasm = 2.0
    var lists = 0.0
    var emoji = 1.0
}

struct SavedNote: Identifiable, Codable, Equatable {
    var id = UUID()
    var text: String
    var health = false
    static let examples = [
        SavedNote(text: "周末喜欢观星。每次出发前，会先看云量和月相，选一块视野开阔、远离路灯的地方。"),
        SavedNote(text: "正在做一本手写的夜空观察册。每页记录当天的时间、观测地点、天气和看见的星座，还会在右下角画一张简单的星图。希望年底能按季节把这些笔记装订起来。"),
        SavedNote(text: "喜欢用短段落读说明。碰到不熟悉的术语，先用一句话解释，再举例。"),
        SavedNote(text: "最近在阳台上种了薄荷和迷迭香。浇水之前会先检查花盆里的土是不是已经干了。"),
        SavedNote(text: "希望周末有时间散步和伸展，户外活动之间留一点休息时间。", health: true),
        SavedNote(text: "在学用手机拍夜景，希望练习长曝光和构图。做拍摄计划时带上三脚架和充电宝。"),
        SavedNote(text: "喜欢手冲咖啡，偏爱带一点果香的浅烘豆。记录配方时用克和毫升。"),
        SavedNote(text: "旅行计划以步行和公共交通为主。喜欢沿河的小路、旧书店和自然博物馆。"),
    ]
}

struct LocalPreferences: Codable, Equatable {
    var favoriteAssets: [UUID]?
    var nickname = "莺"
    var avatar = "🌙"
    var behavior = ResponsePreferences()
    var presets: [String: ResponsePreferences]?
    var global: String?
    var memoryGuidance: String?
    var projectInfo: [String:ProjectInfo]?
    var projects: [String:String]?
    var bindings: [String:String]?
    var cloudRevision: Int?
    var pendingCloud: Bool?
    var enabled = true
    var automatic = true
    var notes = SavedNote.examples
    var installed = [
        "日出", "画板", "财务", "GitHub", "Gmail", "Google Drive", "Google Calendar", "相册", "笔记", "地图", "词典", "音乐", "翻译",
        "天气", "计算器", "阅读",
    ]

    func filtered(_ query: String, healthOnly: Bool) -> [SavedNote] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return notes.filter {
            (!healthOnly || $0.health) && (term.isEmpty || $0.text.localizedCaseInsensitiveContains(term))
        }
    }
    mutating func save(_ input: SavedNote) {
        var note = input
        note.text = note.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !note.text.isEmpty else { return }
        if let index = notes.firstIndex(where: { $0.id == note.id }) {
            notes[index] = note
        } else if !automatic || !notes.contains(where: { $0.text == note.text && $0.health == note.health }) {
            notes.insert(note, at: 0)
        }
    }
    mutating func togglePlugin(_ name: String) {
        if installed.contains(name) { installed.removeAll { $0 == name } } else { installed.append(name) }
    }
}

// Each connected endpoint has its own preferences, separate from demo fixtures.
@MainActor final class PreferenceStore: ObservableObject {
    private let key: String
    let live: Bool
    private let defaults: UserDefaults?
    var hasSavedMemories: Bool { cloud?.models.contains(where: { $0.savedMemories == true }) == true }
    @Published var cloud: HarnessConnection?
    @Published var versions: [PreferenceVersion] = []
    @Published var status = ""
    @Published var syncing = false
    @Published var conflict: PreferenceResult?
    private var applying = false
    @Published var value: LocalPreferences {
        didSet {
            if live && !applying && CloudValue(value) != CloudValue(oldValue) {
                value.pendingCloud = true
                Task { await sync() }
            }
            if let defaults, let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
        }
    }
    init(defaults: UserDefaults?, scope: String? = nil) {
        live = scope != nil
        key = "chatnest.localPreferences.v1" + (scope.map { "." + $0 } ?? "")
        var initial = LocalPreferences()
        if scope != nil {
            initial.behavior.chat = ""
            initial.behavior.kernel = ""
            initial.enabled = false
            initial.notes = []
        }
        self.defaults = defaults
        value =
            defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(LocalPreferences.self, from: $0) }
            ?? initial
    }
}

/// Deliberately excludes note contents, account data, transcripts and credentials.
struct CloudValue: Codable, Equatable {
    var global: String
    var memoryGuidance: String?
    var behavior: ResponsePreferences
    var presets: [String:ResponsePreferences]
    var projectInfo: [String:ProjectInfo]?
    var projects: [String:String]
    var bindings: [String:String]
    var enabled: Bool
    var automatic: Bool
    init(_ value: LocalPreferences) {
        global = value.global ?? ""
        memoryGuidance = value.memoryGuidance ?? ""
        behavior = value.behavior
        presets = value.presets ?? [:]
        projectInfo = value.projectInfo
        projects = value.projects ?? [:]
        bindings = value.bindings ?? [:]
        enabled = value.enabled
        automatic = value.automatic
    }
    func merge(into local: inout LocalPreferences) {
        local.global = global
        local.memoryGuidance = memoryGuidance
        local.behavior = behavior
        local.presets = presets
        local.projectInfo = projectInfo
        local.projects = projects
        local.bindings = bindings
        local.enabled = enabled
        local.automatic = automatic
    }
}

struct PreferenceVersion: Codable, Identifiable {
    var revision: Int
    var date: String
    var id: Int { revision }
}
struct PreferenceResult: Codable {
    var revision: Int
    var versions: [PreferenceVersion]
    var value: CloudValue?
}
struct PreferenceCommand: Encodable {
    var purpose = "preferences"
    var operation: String
    var revision: Int?
    var version: Int?
    var value: CloudValue?
}

extension PreferenceStore {
    func connect(_ connection: HarnessConnection) {
        let firstConnection = cloud == nil
        cloud = connection
        guard firstConnection else { return }
        Task { [weak self] in await self?.sync() }
        Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: UIApplication.didBecomeActiveNotification) {
                guard let self, self.cloud != nil else { return }
                await self.sync()
            }
        }
    }
    func accept(_ result: PreferenceResult) {
        applying = true
        defer { applying = false }
        var local = value
        result.value?.merge(into: &local)
        local.cloudRevision = result.revision
        local.pendingCloud = false
        value = local
        versions = result.versions
        conflict = nil
        status = result.revision == 0 ? "尚未保存" : "已同步 · v\(result.revision)"
    }
    func sync(force: Bool = false, restore: Int? = nil) async {
        guard let cloud, !syncing, conflict == nil || force else { return }
        syncing = true
        defer {
            syncing = false
            #if CHATNEST_PRIVATE
            // No instructions, audio, filenames or credentials in the USB health check.
            let state = conflict != nil ? "conflict" : (status.hasPrefix("未同步") ? "failed" : "synced")
            let voice = cloud.models.first?.cloudVoice == true ? "cloud-voice" : "no-voice"
            let memory = hasSavedMemories ? "saved-memories" : "local-notes"
            let images = cloud.models.first?.imageGeneration == true ? " image-generation" : ""
            try? Data((state + " " + voice + " " + memory + images).utf8).write(
                to: URL.cachesDirectory.appending(path: "preference-status.txt"), options: .atomic)
            #endif
        }
        let saving = force || value.pendingCloud == true
        let snapshot = CloudValue(value)
        let revision = conflict?.revision ?? value.cloudRevision ?? 0
        let command = PreferenceCommand(operation: restore != nil ? "restore" : saving ? "save" : "get",
            revision: revision, version: restore, value: saving && restore == nil ? snapshot : nil)
        status = "正在同步…"
        do {
            let result = try await cloud.cloud(command)
            guard self.cloud != nil else { return }
            if snapshot != CloudValue(value) {
                if saving || restore != nil { value.cloudRevision = result.revision }
                Task { await sync() }
                return
            }
            if !saving && restore == nil && value.cloudRevision == nil && result.revision > 0,
               result.value != snapshot, let existing = defaults?.data(forKey: key), !existing.isEmpty {
                conflict = result
                status = "请选择版本"
                return
            }
            accept(result)
        } catch {
            if !saving && restore == nil && !Task.isCancelled {
                // A foreground transition can race the network reconnect.
                try? await Task.sleep(for: .seconds(1))
                if self.cloud != nil, let latest = try? await cloud.cloud(command),
                   CloudValue(value) == snapshot, latest.revision == (value.cloudRevision ?? 0) {
                    accept(latest)
                    return
                }
            }
            status = "未同步 · " + error.localizedDescription
            if saving || restore != nil, let latest = try? await cloud.cloud(.init(operation: "get")),
               latest.revision != revision {
                if latest.value == CloudValue(value) { accept(latest) }
                else { conflict = latest; status = "其他设备已修改，请选择版本" }
            }
        }
    }
}
