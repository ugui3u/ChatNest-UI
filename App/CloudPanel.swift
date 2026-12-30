import SwiftUI

struct CloudPanel: View {
    @ObservedObject var store: PreferenceStore
    @Environment(\.dismiss) var dismiss
    @State private var preview: PreferenceResult?
    @State private var version = 0
    @State private var issue = ""
    var body: some View {
        NavigationStack {
            Form {
                Section(store.status) {
                    if let conflict = store.conflict {
                        Text("小窝 v\(conflict.revision)").bold()
                        Text(conflict.value?.behavior.chat ?? "")
                        Button("使用小窝版本") { store.accept(conflict) }
                        Button("把本机设置另存为新版") { Task { await store.sync(force: true) } }
                    } else {
                        Button("重新同步") { Task { await store.sync() } }.disabled(store.syncing)
                    }
                    ForEach(store.versions) { entry in
                        Button("v\(entry.revision)   " + entry.date.prefix(16).replacingOccurrences(of: "T", with: " ") + " UTC") {
                            Task {
                                do {
                                    version = entry.revision
                                    preview = try await store.cloud?.cloud(.init(operation:"preview",version:version))
                                } catch { issue = error.localizedDescription }
                            }
                        }
                    }
                    if !issue.isEmpty { Text(issue).foregroundStyle(.red) }
                }
            }.navigationTitle("版本历史").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("完成") { dismiss() } }
                .sheet(isPresented: Binding(get: { preview != nil }, set: { if !$0 { preview = nil } })) {
                    if let p = preview?.value {
                        NavigationStack {
                            List {
                                Section("ChatGPT 的回复方式") { Text(p.behavior.chat) }
                                Section("Kernel") { Text(p.behavior.kernel) }
                                Section(p.behavior.tone) { Text(p.presets.keys.sorted().joined(separator: "、")) }
                                Text("引用笔记\(p.enabled ? "开启" : "关闭") · 自动管理\(p.automatic ? "开启" : "关闭")")
                                Button("将 v\(version) 恢复为新版本") {
                                    Task { await store.sync(restore: version); preview = nil }
                                }.disabled(store.syncing || store.conflict != nil || store.value.pendingCloud == true)
                            }.navigationTitle("版本 \(version)").toolbar { Button("关闭") { preview = nil } }
                        }
                    }
                }
        }
    }
}
