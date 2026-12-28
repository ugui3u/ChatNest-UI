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
    var nickname = "莺"
    var avatar = "🌙"
    var behavior = ResponsePreferences()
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

// Only this application's local preview uses these values.
@MainActor final class PreferenceStore: ObservableObject {
    private static let key = "chatnest.localPreferences.v1"
    private let defaults: UserDefaults?
    @Published var value: LocalPreferences {
        didSet {
            if let defaults, let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: Self.key) }
        }
    }
    init(defaults: UserDefaults?) {
        self.defaults = defaults
        value =
            defaults?.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(LocalPreferences.self, from: $0) }
            ?? LocalPreferences()
    }
}
