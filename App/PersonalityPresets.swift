import SwiftUI

extension ResponsePreferences {
    var isValidPreset: Bool {
        Self.tones.contains(tone) && chat.utf16.count <= 6000 && kernel.utf16.count <= 6000
            && [warmth, enthusiasm, lists, emoji].allSatisfy { [0.0, 1.0, 2.0].contains($0) }
    }
}

struct PersonalityPresets: View {
    @ObservedObject var store: PreferenceStore
    @Binding var draft: ResponsePreferences
    @State private var name = ""
    @State private var input = ""
    @State private var result = ""
    @State private var removing: String?
    private var names: [String] { (store.value.presets ?? [:]).keys.sorted() }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("人格预设").font(.headline)
            Text("预设包含两段指令、语气和四个滑杆。应用或导入后请检查内容，点右上角对勾生效。")
                .font(.footnote).foregroundStyle(.secondary)
            PreferencePanel {
                ForEach(names, id: \.self) { label in
                    HStack {
                        Button(label) {
                            if let preset = store.value.presets?[label] {
                                draft = preset
                                result = "已载入「" + label + "」"
                            }
                        }.lineLimit(1)
                        Spacer()
                        Button(role: .destructive) {
                            removing = label
                        } label: {
                            Image(systemName: "trash").foregroundStyle(.red)
                        }.accessibilityLabel("删除" + label)
                    }.padding()
                    Divider()
                }
                HStack {
                    TextField("新预设名称", text: $name)
                    Button("保存为预设") {
                        let key = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard (1...32).contains(key.count), !names.contains(key) else {
                            result = "请填写未使用的名称，最多 32 个字。"; return
                        }
                        guard draft.isValidPreset else { result = "每段指令最多 6000 个字符。"; return }
                        var presets = store.value.presets ?? [:]
                        presets[key] = draft
                        store.value.presets = presets
                        result = "已保存「" + key + "」"
                        name = ""
                    }.foregroundStyle(.blue)
                }.padding()
            }
            HStack {
                Button("复制预设 JSON") {
                    if let data = try? JSONEncoder().encode(draft) {
                        UIPasteboard.general.string = String(decoding: data, as: UTF8.self)
                        result = "已复制两段指令与语气设置"
                    }
                }
                Spacer()
                Button("导入 JSON") {
                    guard let preset = try? JSONDecoder().decode(ResponsePreferences.self, from: Data(input.utf8)),
                        preset.isValidPreset
                    else { result = "请检查预设格式与指令长度。"; return }
                    draft = preset
                    input = ""
                    result = "已导入草稿，请检查后保存"
                }.disabled(input.isEmpty)
            }.foregroundStyle(.blue)
            TextField("在这里粘贴预设 JSON", text: $input, axis: .vertical).lineLimit(1...4)
                .font(.footnote).padding().background(Color(uiColor: Nest.bar), in: RoundedRectangle(cornerRadius: 18))
            if !result.isEmpty { Text(result).font(.footnote).foregroundStyle(.secondary) }
        }.alert("删除这个预设？", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } })) {
            Button("删除", role: .destructive) {
                if let key = removing { store.value.presets?.removeValue(forKey: key) }
            }
            Button("取消", role: .cancel) {}
        }
    }
}
