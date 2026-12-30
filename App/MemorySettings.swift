import SwiftUI

struct MemorySettings: View {
    @ObservedObject var store: PreferenceStore
    let saved: () -> Void
    @State private var info = false
    private func caption(_ text: String) -> some View {
        Button {
            info = true
        } label: {
            (Text(text).foregroundColor(.secondary) + Text(" 了解更多").foregroundColor(.blue))
                .font(.system(size: 13)).lineSpacing(1.5).multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20)
        }
    }
    var body: some View {
        SettingsPage(title: "记忆") {
            VStack(alignment: .leading, spacing: 8) {
                PreferencePanel {
                    Toggle("启用记忆", isOn: $store.value.enabled).padding(.horizontal, 20).frame(height: 54)
                        .accessibilityIdentifier("memorySwitch")
                }
                caption(store.hasSavedMemories ? "此开关只控制本机笔记的检索。主聊天会按需检索小窝中已导入的记忆，不受此开关影响。" : store.live ? "开启后，普通记忆会随请求发给模型服务检索。健康条目不参与检索。" : "开启后可在本机查看和管理保存的记忆，关闭不会删除已有条目。")
                if store.value.enabled || store.hasSavedMemories {
                    PreferencePanel { SettingLine(title: "保存的记忆", divider: false, action: saved) }.padding(.top, 28)
                    caption(store.hasSavedMemories ? "在这里查看小窝保存的长期记忆和本机笔记。" : store.live ? "开启后，最近保存的 100 条非健康记忆可供服务检索，相关条目会传给模型。关闭不会移除已写入对话的信息。" : "演示记忆仅在本机使用。")
                }
            }
        }.alert(store.hasSavedMemories ? "记忆" : "本地记忆", isPresented: $info) {
            Button("好", role: .cancel) {}
        } message: {
            Text(store.hasSavedMemories ? "小窝的核心和长期资料会在打开列表时刷新。本机笔记可单独编辑和删除。" : "这里的示例与手动添加的条目独立于线上账号。自动管理开启时，重复的新条目只保留一份。")
        }
    }
}

struct SavedNotes: View {
    @ObservedObject var store: PreferenceStore
    @State private var loading = true
    @State private var remote: [String] = []
    @State private var failed = false
    @State private var attempt = 0
    private var filteredRemote: [String] {
        guard !healthOnly else { return [] }
        let local = Set(store.value.notes.map(\.text))
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return remote.filter { !local.contains($0) && (term.isEmpty || $0.localizedCaseInsensitiveContains(term)) }
    }
    @State private var search = ""
    @State private var healthOnly = false
    @State private var edit: SavedNote?
    @State private var confirm = false
    @State private var info = false
    private var visible: [SavedNote] { store.value.filtered(search, healthOnly: healthOnly) }
    private var menu: AnyView {
        AnyView(
            Menu {
                Menu {
                    Picker("筛选", selection: $healthOnly) {
                        Text("全部").tag(false)
                        Text("健康").tag(true)
                    }
                } label: {
                    Text("筛选")
                    Text(healthOnly ? "健康" : "全部")
                }
                Divider()
                Toggle("自动管理", isOn: $store.value.automatic)
                Button(role: .destructive) {
                    confirm = true
                } label: {
                    Label(store.hasSavedMemories ? "删除全部本机笔记" : "全部删除", image: .sdkTrashRemove)
                }
                .disabled(store.value.notes.isEmpty)
                Button {
                    edit = SavedNote(text: "", health: healthOnly)
                } label: {
                    Label("添加记忆", image: .sdkPlusLg)
                }
            } label: {
                Image(uiImage: ChatIcon.ellipsis).frame(width: 44, height: 44).background(
                    Color(uiColor: Nest.bar), in: Circle()
                )
                .shadow(color: .black.opacity(0.12), radius: 16, y: 4)
            }.menuOrder(.fixed).accessibilityLabel("记忆选项").accessibilityIdentifier("memoryOptions"))
    }
    var body: some View {
        SettingsPage(title: "保存的记忆", subtitle: store.hasSavedMemories ? "" : store.live ? "本机" : "旧版", bottom: 86, trailing: menu) {
            VStack(spacing: 24) {
                if store.hasSavedMemories {
                    if failed {
                        Button("暂时无法读取小窝记忆，点此重试") { attempt += 1 }.foregroundStyle(.blue)
                    } else if !loading {
                        Text("小窝 · \(remote.count) 条长期记忆").font(.footnote).foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 20)
                    }
                } else {
                VStack(alignment: .leading, spacing: 12) {
                    Button {
                        info = true
                    } label: {
                        (Text("你可以搜索、筛选或编辑本机条目。点右上角的菜单，还可以添加记忆或管理现有的记录。").foregroundColor(
                            Color(uiColor: Nest.muted))
                            + Text(" 了解更多").foregroundColor(.blue))
                            .font(.system(size: 14)).lineSpacing(2).multilineTextAlignment(.leading)
                    }
                    Button {
                        info = true
                    } label: {
                        Text("试用增强记忆功能").font(.system(size: 16, weight: .medium))
                            .frame(maxWidth: .infinity, minHeight: 44).foregroundStyle(Color(uiColor: Nest.canvas))
                            .background(Color(uiColor: Nest.ink), in: Capsule())
                    }
                }.padding(16).background(Color(uiColor: Nest.bar), in: RoundedRectangle(cornerRadius: 24)).padding(
                    .horizontal, 20)
                }
                PreferencePanel {
                    if loading {
                        ForEach(0..<10, id: \.self) { _ in
                            Capsule().fill(.secondary.opacity(0.12)).frame(height: 26).padding(.vertical, 20).padding(
                                .horizontal, 20)
                            Divider().padding(.leading, 20)
                        }
                    } else if failed && visible.isEmpty {
                        Text("本机暂无笔记").foregroundStyle(.secondary).padding()
                    } else if visible.isEmpty && filteredRemote.isEmpty {
                        Text("没有匹配的记忆").foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.top, 30)
                        Button("添加记忆") { edit = SavedNote(text: "", health: healthOnly) }.foregroundStyle(.blue)
                            .padding(20)
                    } else {
                        ForEach(filteredRemote, id: \.self) { text in
                            Text(verbatim: text).lineSpacing(4.5).textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(20)
                            Divider().padding(.leading, 20)
                        }
                        if store.hasSavedMemories && !visible.isEmpty {
                            Text("本机笔记").font(.footnote).foregroundStyle(.secondary).padding(.top, 12)
                        }
                        ForEach(visible) { note in
                            Button {
                                edit = note
                            } label: {
                                Text(verbatim: note.text).lineSpacing(4.5).multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading).padding(20).contentShape(
                                        Rectangle())
                            }
                            if note.id != visible.last?.id { Divider().padding(.leading, 20) }
                        }
                    }
                }
            }
        }
        .overlay(alignment: .bottom) { BottomSearch(placeholder: "搜索记忆", query: $search) }
        .task(id: attempt) {
            loading = true
            failed = false
            if store.hasSavedMemories, let connection = store.cloud {
                do { remote = try await connection.savedNotes() }
                catch { failed = true }
            } else { try? await Task.sleep(for: .milliseconds(320)) }
            loading = false
        }
        .sheet(item: $edit) { note in NoteEditor(store: store, note: note) }
        .alert("删除全部本地记忆？", isPresented: $confirm) {
            Button("取消", role: .cancel) {}
            Button("全部删除", role: .destructive) { store.value.notes = [] }
        } message: {
            Text("将移除全部 \(store.value.notes.count) 条，包括筛选结果之外的记忆。此操作无法撤销。")
        }
        .alert("增强记忆尚未接入", isPresented: $info) {
            Button("好", role: .cancel) {}
        } message: {
            Text("当前只管理本机条目。点右上角可添加记忆，点已有条目可编辑或删除。")
        }
    }
}

private struct NoteEditor: View {
    @ObservedObject var store: PreferenceStore
    @State var note: SavedNote
    @Environment(\.dismiss) private var dismiss
    @State private var confirm = false
    private var existing: Bool { store.value.notes.contains(where: { $0.id == note.id }) }
    var body: some View {
        NavigationStack {
            Form {
                TextEditor(text: $note.text).frame(minHeight: 150).accessibilityIdentifier("noteText")
                if store.live && note.text.utf16.count > 4000 { Text("记忆内容最多 4000 个字符。").foregroundStyle(.red) }
                Toggle("健康", isOn: $note.health).accessibilityIdentifier("healthNote")
                if existing { Button("删除这条记忆", role: .destructive) { confirm = true } }
            }.navigationTitle(existing ? "编辑记忆" : "添加记忆").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("保存") {
                            store.value.save(note); dismiss()
                        }
                        .disabled(
                            note.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || (store.live && note.text.utf16.count > 4000))
                    }
                }
                .alert("删除这条记忆？", isPresented: $confirm) {
                    Button("取消", role: .cancel) {}
                    Button("删除", role: .destructive) {
                        store.value.notes.removeAll { $0.id == note.id }; dismiss()
                    }
                }
        }
    }
}
