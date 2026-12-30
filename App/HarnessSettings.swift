import SwiftUI
import UniformTypeIdentifiers

private struct ChatBackupDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct BackupPanel: View {
    @ObservedObject var model: Workspace
    let file: URL
    @State private var document: ChatBackupDocument?
    @State private var exporting = false
    @State private var importing = false
    @State private var choosingFolder = false
    @State private var result = ""

    private func restore(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            guard let merge = model.restoreBackup else { return }
            let n = try merge(Data(contentsOf: url, options: .mappedIfSafe))
            result = "已恢复 \(n) 个窗口，现有窗口保持不变。"
        } catch { result = (error as? HarnessError)?.errorDescription ?? "请检查备份格式或可用空间。" }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("聊天备份").font(.headline)
            Text("按服务保留最近 3 个使用日的本机快照。卸载前请导出到 App 之外。JSON 含聊天和附件明文，不含服务令牌。恢复只补缺失窗口，Kernel 为空时才恢复。")
                .font(.footnote).foregroundStyle(.secondary)
            HStack {
                Button("导出到文件") {
                    model.saveChat?()
                    do {
                        document = ChatBackupDocument(data: try Data(contentsOf: file))
                        exporting = true
                    } catch { result = "无法读取当前存档。" }
                }
                Spacer()
                Button("从文件恢复") { choosingFolder = false; importing = true }
            }
            Button(model.folderBackupEnabled ? "停止文件夹自动备份" : "选择自动备份文件夹") {
                if model.folderBackupEnabled { try? model.backupFolder?(nil) }
                else { choosingFolder = true; importing = true }
            }
            Text("启用后会持续更新所选文件夹里的同一个明文副本。请选择私人文件夹。选择云盘会通过该服务同步，停用后已有文件仍会保留。")
                .font(.footnote).foregroundStyle(.secondary)
            Menu("恢复本机快照") {
                ForEach(SessionBackup.list(file), id: \.self) { url in
                    Button(url.deletingPathExtension().lastPathComponent) { restore(url) }
                }
            }.disabled(SessionBackup.list(file).isEmpty)
            if let problem = model.backupProblem { Text(problem).foregroundStyle(.red) }
            if !result.isEmpty { Text(result).font(.footnote) }
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "ChatNest-聊天备份") {
            if case .failure = $0 { result = "导出未完成。" }
            document = nil
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: choosingFolder ? [.folder] : [.json]) { value in
            guard case .success(let url) = value else { return }
            if choosingFolder {
                do { try model.backupFolder?(url) }
                catch { result = "无法使用此文件夹，请重新选择。" }
            } else { restore(url) }
        }
    }
}

struct HarnessSettings: View {
    @ObservedObject var model: Workspace
    @AppStorage("nest.siteIcons") private var icons = false
    @State private var address = ""
    @State private var token = ""
    @State private var problem = ""
    @State private var busy = false
    @State private var confirm = false
    @State private var lookup: Task<Void, Never>?

    var body: some View {
        SettingsPage(title: "模型服务") {
            VStack(alignment: .leading, spacing: 16) {
                if let server = model.connection {
                    Label("已连接 · " + (server.endpoint.host ?? ""), systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green).accessibilityIdentifier("connectedHost")
                    if server.models.contains(where: \.search) {
                        Toggle(
                            "允许支持的模型联网搜索",
                            isOn: Binding(
                                get: { model.connection?.search ?? false },
                                set: { model.connection?.search = $0 }))
                        Toggle("加载网站图标", isOn: $icons)
                        Text("开启后会向 Google 图标服务发送网站域名。关闭时使用内置图标或首字母。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    Text("在输入框中点模型名切换。输入 /回顾 总结当前对话，或输入 /计划 加上目标。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                #if CHATNEST_PRIVATE
                if model.connection == nil, let saved = DeviceService.saved() {
                    Button("重新连接小窝") { model.activate?(saved) }.disabled(busy)
                }
                #endif
                if model.connection?.models.contains(where: { $0.gatewayMemory == true }) == true {
                    Text("小窝已接入 · 使用付费模型。当前会话会发给小窝，使用与 Kelivo 共用的服务端记忆。记忆设置仅管理 ChatNest 本地笔记。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if let file = model.sessionURL { BackupPanel(model: model, file: file) }
                if model.canAttach() {
                    Text("发送后，所选照片的压缩图或文件提取的文字会随对话交给模型服务。支持照片、文字版 PDF 和 UTF-8 文本。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Text("ChatNest Harness").font(.headline)
                PreferencePanel {
                    TextField("服务地址", text: $address)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                        .accessibilityIdentifier("hostURL").padding()
                    Divider()
                    SecureField("服务访问令牌（本机可留空）", text: $token)
                        .textInputAutocapitalization(.never).accessibilityIdentifier("hostToken").padding()
                }.disabled(busy)
                Text("只连接你信任的服务。真机请填 HTTPS 地址，模拟器可以连接 Mac 的 127.0.0.1。手动输入的令牌仅在本次启动期间使用，请勿填模型 API Key。")
                    .font(.footnote).foregroundStyle(.secondary)
                Text("连接后，当前会话、昵称与行为偏好会发给服务和所选模型。本地笔记默认关闭。会话保存在本机，按服务地址分开。")
                    .font(.footnote).foregroundStyle(.secondary)
                if !problem.isEmpty { Text(problem).foregroundStyle(.red).font(.footnote) }
                Button {
                    busy = true
                    problem = ""
                    lookup = Task { @MainActor in
                        defer { busy = false }
                        do {
                            let server = try await HarnessConnection(address: address, token: token).checked()
                            try Task.checkCancellation()
                            model.activate?(server)
                            token = ""
                        } catch {
                            if !Task.isCancelled { problem = error.localizedDescription }
                        }
                    }
                } label: {
                    Text(busy ? "正在连接…" : "连接并使用").fontWeight(.medium)
                        .foregroundStyle(Color(uiColor: Nest.canvas)).frame(maxWidth: .infinity).padding(14)
                        .background(Color(uiColor: Nest.ink), in: Capsule())
                }.disabled(busy).accessibilityIdentifier("connectHost")
                if model.connection != nil {
                    Button("返回离线演示") { model.activate?(nil) }.foregroundStyle(.blue).disabled(busy)
                    Button("清空助手对话") { confirm = true }.foregroundStyle(.red)
                        .alert("清空本机的助手对话？", isPresented: $confirm) {
                            Button("清空", role: .destructive) { model.clearKernel() }
                            Button("取消", role: .cancel) {}
                        }
                }
            }.onAppear { address = model.connection?.endpoint.absoluteString ?? model.lastAddress }
                .onDisappear { lookup?.cancel() }
        }
    }
}
