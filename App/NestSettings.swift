import SwiftUI

struct NestSettings: View {
    @ObservedObject var model: Workspace
    @Environment(\.dismiss) private var dismiss
    @State private var alert = ""
    @ObservedObject var preferences: PreferenceStore
    var push: (SettingsRoute) -> Void
    @State private var general = false
    private let rows: [(String, ImageResource)] = [
        ("常规", .sdkSettingsCog), ("钱包", .sdkCreditCard), ("用量与限额", .sdkAnalytics), ("通知", .sdkBell),
        ("语音", .sdkVoice4Bars), ("安全防护", .sdkShieldCheck), ("账户安全与登录", .sdkLockKeyHole), ("Codex", .localDesktop),
        ("存储", .localStorage), ("数据管理", .sdkArchive),
    ]
    private var ink: Color { Color(uiColor: Nest.ink) }
    private func panel<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 0, content: content)
            .background(Color(uiColor: Nest.bar), in: RoundedRectangle(cornerRadius: 26))
            .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(Color.primary.opacity(0.1)))
    }
    private func row(_ title: String, _ icon: ImageResource, detail: String? = nil, disclosure: Bool = true)
        -> some View
    {
        Button {
            switch title {
            case "账户": push(.account)
            case "自定义 ChatGPT": push(.customize)
            case "常规": general = true
            default: alert = title
            }
        } label: {
            HStack(spacing: 12) {
                Image(icon).renderingMode(.template).frame(width: 22).offset(x: 1, y: 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    if let detail { Text(detail).foregroundStyle(.secondary).font(.system(size: 13)) }
                }
                Spacer()
                if title == "账户" { Text(preferences.value.nickname).lineLimit(1).foregroundStyle(.secondary) }
                if disclosure { Image(uiImage: ChatIcon.chevron).foregroundStyle(.tertiary) }
            }.padding(.horizontal, 16).frame(height: detail == nil ? 54 : 70).contentShape(Rectangle())
        }.foregroundStyle(title == "退出登录" ? Color.red : ink).accessibilityIdentifier("settings-" + title)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color(uiColor: Nest.canvas).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 32) {
                    VStack(alignment: .leading, spacing: 8) {
                        panel {
                            Toggle(isOn: $model.modern) {
                                HStack(spacing: 12) {
                                    Image(.sdkFlask)
                                    Text("新版 ChatGPT 界面")
                                }
                            }.padding(.horizontal, 16).frame(height: 54)
                        }
                        Text("通过全新设计的主屏幕和新增标签页，探索 ChatGPT 的更多用法。")
                            .font(.system(size: 13)).foregroundStyle(.secondary).lineSpacing(2)
                            .padding(.horizontal, 20).frame(minHeight: 40, alignment: .topLeading)
                    }
                    panel {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("借助 ChatGPT 解锁更多可能").frame(maxWidth: 175, alignment: .leading)
                                Text("获得更高限额及高级功能使用权。").font(.system(size: 13)).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                            Button {
                                alert = "升级"
                            } label: {
                                Text("升级").font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(Color(uiColor: Nest.canvas)).frame(width: 62, height: 40)
                                    .background(ink, in: Capsule())
                            }
                        }.padding(.horizontal, 24).frame(minHeight: 94)
                    }
                    panel {
                        row("账户", .sdkAvatarProfile)
                        Divider().padding(.leading, 52)
                        row("添加账户", .sdkPlusLg, disclosure: false)
                    }
                    panel { row("自定义 ChatGPT", .sdkSettingsSlider, detail: "个性、记忆、插件等") }
                    panel {
                        ForEach(rows.indices, id: \.self) { i in
                            if i != 0 { Divider().padding(.leading, 52) }
                            row(rows[i].0, rows[i].1)
                        }
                    }
                    panel { row("退出登录", .sdkExitLogout, disclosure: false) }
                }
                .padding(.horizontal, 16).padding(.top, 94).padding(.bottom, 44)
            }.accessibilityIdentifier("settingsScroll")
            ZStack {
                Text("设置").font(.system(size: 17, weight: .semibold))
                HStack {
                    RoundControl(icon: UIImage(resource: .sdkXCrossed), title: "关闭") { dismiss() }
                    Spacer()
                    RoundControl(icon: UIImage(resource: .sdkInfo), title: "关于") { alert = "关于 ChatNest" }
                }
            }.padding(16)
                .background {
                    Rectangle().fill(.ultraThinMaterial).overlay(Color(uiColor: Nest.canvas).opacity(0.66))
                        .mask(
                            LinearGradient(
                                stops: [.init(color: .black, location: 0.7), .init(color: .clear, location: 1)],
                                startPoint: .top, endPoint: .bottom))
                }
        }
        .font(.system(size: 17)).foregroundStyle(ink).buttonStyle(.plain)

        .sheet(isPresented: $general) {
            NavigationStack {
                Form {
                    Picker("外观", selection: $model.theme) {
                        Text("跟随系统").tag(0)
                        Text("浅色").tag(1)
                        Text("深色").tag(2)
                    }
                    Toggle("头像动画", isOn: $model.animated)
                    Section {
                        Button("恢复默认卡片顺序") { model.order = ToolCard.allCases }
                        if model.pinned != nil { Button("取消置顶") { model.pinned = nil } }
                    }
                }.navigationTitle("常规").navigationBarTitleDisplayMode(.inline)
                    .toolbar { Button("完成") { general = false } }
            }
        }
        .alert(alert, isPresented: Binding(get: { !alert.isEmpty }, set: { if !$0 { alert = "" } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text(alert == "关于 ChatNest" ? "ChatNest 本地预览。对话使用示例回复，不连接在线账户。" : "本地预览版尚未接入这项服务。")
        }
    }
}

struct KernelProfileSettings: View {
    @ObservedObject var model: Workspace
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View {
        NavigationStack {
            Form {
                Section("助手名称") {
                    TextField("Kernel", text: $name).accessibilityIdentifier("assistantName")
                }
                Toggle("头像动画", isOn: $model.animated)
                Section {
                    Text("名称和头像动画仅在本机生效，聊天使用本地模拟回复。").font(.footnote).foregroundStyle(.secondary)
                }
            }.navigationTitle("自定义 ChatGPT").navigationBarTitleDisplayMode(.inline)
                .onAppear { name = model.name }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("保存") {
                            model.name = trimmed; dismiss()
                        }.disabled(trimmed.isEmpty || trimmed.count > 16)
                    }
                }
        }
    }
}
