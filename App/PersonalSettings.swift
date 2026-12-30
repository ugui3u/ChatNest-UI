import SwiftUI

struct PersonalSettings: View {
    @ObservedObject var store: PreferenceStore
    let push: (SettingsRoute) -> Void
    @State private var service = ""
    private let services: [(String, ImageResource, String)] = [
        ("电子邮箱", .prefMail, "未连接"), ("日历", .prefCalendar, "未连接"), ("联系人", .prefContact, "未连接"),
        ("提醒事项", .prefReminder, "连接"), ("钱包", .prefWallet, "不可用"), ("密码", .prefPassword, "未连接"),
        ("财务", .cardFinance, "未连接"),
    ]
    private let devices: [(String, ImageResource, String)] = [
        ("设备", .prefDevice, "本机"), ("浏览器", .prefBrowser, "未连接"), ("位置", .prefLocation, "关"),
    ]
    private func group(_ items: [(String, ImageResource, String)]) -> some View {
        PreferencePanel {
            ForEach(items.indices, id: \.self) { index in
                let entry = items[index]
                SettingLine(
                    title: entry.0, icon: UIImage(resource: entry.1), detail: entry.2, divider: index < items.count - 1
                ) { service = entry.0 }
            }
        }
    }
    var body: some View {
        SettingsPage(title: "自定义") {
            VStack(spacing: 32) {
                PreferencePanel {
                    SettingLine(
                        title: "插件", icon: ToolCard.plugins.icon, detail: "已添加 \(store.value.installed.count) 个"
                    ) { push(.plugins) }
                    SettingLine(title: "记忆", icon: UIImage(resource: .prefMemory)) { push(.memory) }
                    SettingLine(
                        title: "行为", icon: UIImage(resource: .prefBehavior), detail: store.value.behavior.tone,
                        divider: false
                    ) { push(.behavior) }
                }
                group(services)
                group(devices)
            }
        }
        .alert(service, isPresented: Binding(get: { !service.isEmpty }, set: { if !$0 { service = "" } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text("本地预览未连接此服务，也不会读取你的资料。")
        }
    }
}

struct BehaviorSettings: View {
    @ObservedObject var store: PreferenceStore
    let name: String
    @State private var draft: ResponsePreferences
    @State private var kernel = false
    @State private var showVersions = false
    @State private var original: ResponsePreferences
    @Environment(\.dismiss) private var dismiss
    @FocusState private var editing: Bool
    init(store: PreferenceStore, name: String) {
        self.store = store
        self.name = name
        _draft = State(initialValue: store.value.behavior)
        _original = State(initialValue: store.value.behavior)
    }
    private var saveButton: AnyView {
        let changed = draft != original
        return AnyView(
            Button {
                store.value.behavior = draft
                dismiss()
            } label: {
                Image(.sdkCheckLg).foregroundStyle(.white).frame(width: 44, height: 44)
                    .background(changed ? Color.blue : Color.gray.opacity(0.34), in: Circle()).shadow(
                        color: .black.opacity(0.08), radius: 16, y: 5)
            }.disabled(!changed || (store.live && !draft.isValidPreset) || store.syncing || store.conflict != nil || original != store.value.behavior).accessibilityLabel("保存行为")
                .accessibilityIdentifier("behaviorSave"))
    }
    var body: some View {
        ScrollViewReader { proxy in
            SettingsPage(title: "", trailing: saveButton) {
                VStack(alignment: .leading, spacing: 0) {
                    PreferencePanel {
                        VStack(alignment: .leading, spacing: 8) {
                            Image(.prefBehavior).resizable().frame(width: 32, height: 32).padding(.bottom, 4)
                            Text("行为").font(.system(size: 20, weight: .semibold))
                            Text("选择 ChatGPT 回复你和为你处理任务的方式。").font(.system(size: 15)).foregroundStyle(
                                Color(uiColor: Nest.muted))
                        }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
                    }
                    Picker("助手", selection: $kernel) {
                        Text("ChatGPT").tag(false)
                        Text(name).tag(true)
                    }.pickerStyle(.segmented).padding(.top, 16)
                        .onChange(of: kernel) { editing = false }
                    Text(kernel ? "“\(name)”的任务处理方式" : "ChatGPT 的回复方式").fontWeight(.semibold).foregroundStyle(
                        .secondary
                    )
                    .padding(.leading, 16).padding(.top, 24).padding(.bottom, 8)
                    PreferencePanel {
                        TextEditor(text: kernel ? $draft.kernel : $draft.chat)
                            .id(kernel).scrollContentBackground(.hidden).font(.system(size: 16)).lineSpacing(2)
                            .focused($editing).padding(.horizontal, 15).padding(.vertical, 10).frame(height: 164)
                            .accessibilityLabel(kernel ? "任务处理方式" : "回复方式")
                            .accessibilityIdentifier("behaviorText")
                    }.id("editorPanel")
                    if kernel {
                        Text(store.live ? "助手会继承全局指令，这里的补充只用于助手对话。" : "这里的指令只保存在本机。\(name) 当前使用示例回复，不会执行指令。")
                            .font(.system(size: 13)).foregroundStyle(.secondary).padding(.horizontal, 20).padding(
                                .top, 8)
                    } else {
                        if store.live {
                            Text("全局指令适用于所有聊天。项目内如有冲突，优先采用项目指令。")
                                .font(.footnote).foregroundStyle(.secondary).padding(.horizontal,20).padding(.top,8)
                        }
                        controls.padding(.top, 36)
                    }
                    if store.live && !draft.isValidPreset { Text("每段指令最多 6000 个字符。").foregroundStyle(.red) }
                    if store.live { PersonalityPresets(store: store, draft: $draft).padding(.top, 28) }
                    if store.cloud != nil {
                        PreferencePanel {
                            SettingLine(title: "版本历史", detail: store.status, divider: false) { showVersions = true }
                        }.padding(.top, 24)
                        if original != store.value.behavior {
                            Text("其他设备修改了回复方式。请先复制当前草稿，再载入最新版本。")
                                .font(.footnote).foregroundStyle(.secondary)
                            Button("载入最新版本") { original = store.value.behavior; draft = original }
                        }
                    }
                }
            }.sheet(isPresented: $showVersions) { CloudPanel(store: store) }
            .onChange(of: store.value.behavior) { _, next in
                if draft == original || showVersions { draft = next; original = next }
            }.task(id: editing) {
                guard editing else { return }
                // Let the system keyboard resize the sheet before centering the editor.
                try? await Task.sleep(for: .milliseconds(260))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: 0.18)) {
                    proxy.scrollTo("editorPanel", anchor: UnitPoint(x: 0.5, y: 0.63))
                }
            }
        }
    }
    private var controls: some View {
        PreferencePanel {
            HStack {
                Text("风格和语气")
                Spacer()
                Menu {
                    Picker("风格和语气", selection: $draft.tone) {
                        ForEach(ResponsePreferences.tones, id: \.self) { Text($0).tag($0) }
                    }
                } label: {
                    HStack(spacing: 2) {
                        Text(draft.tone).foregroundStyle(.secondary)
                        Image(.sdkChevronUpDown).foregroundStyle(.secondary)
                    }.frame(height: 52).contentShape(Rectangle())
                }.accessibilityIdentifier("toneMenu")
            }.padding(.horizontal, 24)
            degree("亲切程度", $draft.warmth)
            degree("热情程度", $draft.enthusiasm)
            degree("标题和列表", $draft.lists)
            degree("表情符号", $draft.emoji)
        }
    }
    private func degree(_ title: String, _ value: Binding<Double>) -> some View {
        VStack(spacing: 0) {
            Divider().padding(.leading, 24).padding(.trailing, 16)
            HStack {
                Text(title)
                Spacer()
                Slider(value: value, in: 0...2, step: 1).tint(Color(red: 0, green: 0.65, blue: 1))
                    .frame(width: 136).accessibilityLabel(title)
                    .background {
                        HStack(spacing: 0) {
                            ForEach(0..<3) { index in
                                if index > 0 { Spacer() }
                                Circle().fill(.secondary.opacity(0.48)).frame(width: 3, height: 3)
                                    .opacity(value.wrappedValue == Double(index) ? 0 : 1)
                            }
                        }.padding(.horizontal, 17).offset(y: 9)
                    }
            }.padding(.horizontal, 24).frame(height: 60.5)
        }
    }
}

struct BottomSearch: View {
    let placeholder: String
    @Binding var query: String
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 0) {
            Image(uiImage: ChatIcon.search).frame(width: 46, height: 46)
            TextField("", text: $query).focused($focused).overlay {
                if query.isEmpty && !focused {
                    Text(placeholder).foregroundStyle(.secondary).frame(
                        maxWidth: .infinity, alignment: placeholder == "搜索记忆" ? .leading : .center
                    ).allowsHitTesting(false)
                }
            }
            .submitLabel(.search).accessibilityLabel(placeholder).accessibilityIdentifier("settingsSearch")
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(.sdkXCrossed).frame(width: 46, height: 46)
                }.accessibilityLabel("清除")
            } else if placeholder == "搜索插件" {
                Image(uiImage: ChatIcon.mic).frame(width: 46, height: 46)
            }
        }.background(Color(uiColor: Nest.bar).opacity(0.84), in: Capsule()).background(.thinMaterial, in: Capsule())
            .shadow(color: .black.opacity(0.12), radius: 17, y: 4).padding(.horizontal, 20).padding(.bottom, 4)
            .background {
                LinearGradient(
                    colors: [.clear, Color(uiColor: Nest.canvas).opacity(0.97)], startPoint: .top, endPoint: .bottom
                )
                .ignoresSafeArea(edges: .bottom).allowsHitTesting(false)
            }
            .contentShape(Rectangle()).onTapGesture { focused = true }
            .buttonStyle(.plain).foregroundStyle(Color(uiColor: Nest.ink))
    }
}
