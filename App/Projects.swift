import SwiftUI
import Combine
import PhotosUI
import UniformTypeIdentifiers

struct ProjectSource: Codable, Equatable {
    var name: String
    var text: String
}

private struct ProjectGlyph: View {
    let index: Int
    let size: CGFloat
    var body: some View {
        let images = ProjectInfo.icons
        Image(images[images.indices.contains(index) ? index : 0])
            .renderingMode(.template).resizable().scaledToFit().frame(width: size, height: size)
    }
}

struct ProjectInfo: Codable, Equatable {
    var name = ""
    var icon = 0
    var color = 0
    var pinned = false
    var sources: [ProjectSource] = []
    // The index is persisted in project preferences. Keep the order stable across clients.
    static let icons: [ImageResource] = [
        .sdkFolderDocumentsFinder, .sdkDollarCircle, .sdkBook, .sdkGraduationCap, .sdkPencil, .sdkWriting, .hubBraces,
        .sdkTerminal, .sdkMusic, .sdkSoraBasicPopcorn, .sdkPens, .hubPalette, .hubScope, .sdkHealth, .sdkLotus,
        .sdkSuitcaseWorkBusiness, .sdkBarChart, .hubWeight, .sdkDumbbell, .sdkNotebook, .hubBalance, .sdkGlobeSpin,
        .sdkPlane, .sdkGlobeRealTimeSearch, .sdkSettingsWrench, .sdkPaw, .hubFlask, .sdkBrain, .sdkLove, .sdkPlantDesk,
    ]
    static let iconNames = [
        "文件夹", "美元", "书", "毕业帽", "铅笔", "钢笔", "大括号", "终端", "音乐", "爆米花", "画笔", "调色盘", "听诊器", "医疗", "莲花", "公文包", "图表",
        "壶铃", "哑铃", "笔记本", "天平", "地球仪", "飞机", "地球", "扳手", "爪印", "烧瓶", "大脑", "爱心", "盆栽",
    ]
    static let colors: [Color] = [
        Color.primary, Color(red: 1, green: 0.23, blue: 0.22),
        Color(red: 1, green: 0.43, blue: 0.08), Color(red: 1, green: 0.75, blue: 0),
        Color(red: 0, green: 0.70, blue: 0.27), Color(red: 0, green: 0.5, blue: 1),
        Color(red: 0.65, green: 0.46, blue: 0.98),
    ]
    var glyph: some View { symbol(20) }
    func symbol(_ size: CGFloat) -> some View {
        ProjectGlyph(index: icon, size: size)
            .foregroundStyle(Self.colors.indices.contains(color) ? Self.colors[color] : .primary)
    }
}

extension LocalPreferences {
    var fitsProjectBudget: Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.withoutEscapingSlashes]
        guard let bytes = try? encoder.encode(CloudValue(self)) else { return false }
        return bytes.count <= 384000
    }
    func info(_ id: String) -> ProjectInfo { projectInfo?[id] ?? ProjectInfo(name: id) }
    var projectIDs: [String] {
        (projects ?? [:]).keys.sorted {
            let a = info($0), b = info($1)
            return a.pinned != b.pinned ? a.pinned : a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }
}

private enum HubDocument: Hashable {
    case locked, drive, source(String)
    @ViewBuilder var page: some View {
        switch self {
        case .locked:
            ContentUnavailableView("暂无已锁定聊天", systemImage: "lock", description: Text("小窝暂不支持锁定聊天。"))
                .navigationTitle("已锁定聊天").navigationBarTitleDisplayMode(.inline)
        case .drive:
            ContentUnavailableView(
                "尚未连接 Google Drive", systemImage: "externaldrive",
                description: Text("可通过资料空间右上角的加号从「文件」选取资料。"))
        case .source(let text):
            ScrollView { Text(verbatim: text).padding().textSelection(.enabled) }
        }
    }
}

/// Keep each list mounted so an interactive return reveals its original scroll position.
private struct HubLayer<Content: View, Header: View, Dock: View>: View {
    let pan: PageBackPan
    let current: Bool
    let nested: Bool
    let back: () -> Void
    @ViewBuilder let content: () -> Content
    @ViewBuilder let header: (CGFloat) -> Header
    @ViewBuilder let dock: (CGFloat) -> Dock

    @State private var path: [HubDocument] = []
    @State private var arrived = false
    @State private var leaving = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var distance: CGFloat = 0
    @State private var cover: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let x = arrived && !leaving ? min(width, distance) : width
            let progress = x / max(1, width)
            ZStack {
                Color.black.opacity(0.10 * (1 - progress)).ignoresSafeArea()
                NavigationStack(path: $path) {
                    content()
                        .background(Color(uiColor: Nest.canvas).ignoresSafeArea())
                        .toolbar(.hidden, for: .navigationBar)
                        .navigationDestination(for: HubDocument.self) { $0.page }
                }
                .background(Color(uiColor: Nest.canvas).ignoresSafeArea())
                .mask {
                    RoundedRectangle(cornerRadius: min(60, x * 2), style: .continuous).ignoresSafeArea()
                }
                .offset(x: x)
                // Keep the previous page's title and search bar mounted during the entire pop.
                if path.isEmpty {
                    VStack(spacing: 0) {
                        header(x)
                        Spacer(minLength: 0)
                        dock(x)
                    }
                    .opacity(nested ? 1 : min(1, (1 - progress) * 2))
                }
            }
            .offset(x: reduceMotion ? 0 : -0.30 * width * cover)
            .onChange(of: current, initial: true) { _, visible in
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.32)) { cover = visible ? 0 : 1 }
            }
            .onReceive(pan.events) { event in
                guard !leaving, path.isEmpty else { return }
                if !current {
                    switch event {
                    case .drag(let dx): cover = 1 - min(1, dx / max(1, width))
                    case .cancel: withAnimation(.smooth(duration: 0.24)) { cover = 1 }
                    case .finish: withAnimation(.smooth(duration: 0.26)) { cover = 0 }
                    }
                    return
                }
                switch event {
                case .drag(let dx): distance = dx
                case .cancel: withAnimation(.smooth(duration: 0.24)) { distance = 0 }
                case .finish: leave()
                }
            }
        }
        .onChange(of: path.isEmpty) { pan.gesture.isEnabled = $1 }
        .allowsHitTesting(current && !leaving)
        .accessibilityHidden(!current)
        .onAppear {
            withAnimation(reduceMotion ? nil : .snappy(duration: 0.32)) { arrived = true }
        }
    }

    private func leave() {
        guard !leaving else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.26), completionCriteria: .logicallyComplete) {
            leaving = true
        } completion: { back() }
    }
}

struct ProjectHub: View {
    let pan = PageBackPan()
    let updates = PassthroughSubject<Void, Never>()
    let origin: NestTab
    let accent: ChatAccent
    var coveredByChat = false
    @ObservedObject var prefs: PreferenceStore
    let chats: ChatStore
    let open: (UUID?, String?, String, ChatAttachment?) -> Void
    let initial: ToolCard
    let initialProject: String?
    let sessionFile: URL?
    var changedProject: ((String?) -> Void)? = nil
    @State private var imports: [Message] = []
    @State private var deleting: Message?
    @State private var viewing: Message?
    private var directory: URL? {
        guard let file = sessionFile else { return nil }
        return URL.applicationSupportDirectory.appending(path: "LibraryAssets", directoryHint: .isDirectory)
            .appending(path: file.deletingPathExtension().lastPathComponent, directoryHint: .isDirectory)
    }
    private func loadLibrary() {
        guard let directory, FileManager.default.fileExists(atPath: directory.path) else { return }
        do {
            let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            imports = try files.filter { $0.pathExtension == "json" }.map {
                try JSONDecoder().decode(Message.self, from: Data(contentsOf: $0))
            }
        } catch { warning = "读取本机资料失败，已保留原文件。" }
    }
    private func openChat(_ project: String, thread: UUID? = nil, text: String = "", file: ChatAttachment? = nil) {
        focused = false
        dictation?.cancel()
        if active != project { active = project; tab = 0 }
        question = ""
        open(thread, project, text, file)
    }
    private func accept(_ file: ChatAttachment) {
        if let active { openChat(active, text: question, file: file); return }
        guard let directory else { warning = "请先连接小窝再添加本机资料。"; return }
        var message = Message(.user, file.name)
        message.attachment = file
        message.sentAt = Date()
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let dest = directory.appending(path: message.id.uuidString + ".json")
            try JSONEncoder().encode(message).write(
                to: dest, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            imports.append(message)
            query = ""; detail = nil
            if filter != 2 || file.photo == nil { filter = 0 }
        } catch { warning = "保存失败，请检查本机存储空间。" }
    }
    @State private var started = false
    @State private var active: String?
    @State private var tab = 0
    @State private var filter = 0
    @State private var query = ""
    private struct ProjectTarget: Identifiable {
        let id: String
        var promptOnly = false
    }
    @State private var editing: ProjectTarget?
    @State private var sharing: ProjectTarget?
    @State private var removing: String?
    @State private var importing = false
    @State private var warning = ""
    @State private var question = ""
    @State private var refresh = 0
    let close: () -> Void
    private var value: LocalPreferences { prefs.value }
    private var busy: Bool { prefs.syncing || value.pendingCloud == true || prefs.conflict != nil }
    private var library: Bool { initial != .projects && active == nil }
    private var entries: [Message] {
        let attachments = chats.items.lazy.filter { !$0.archived }.flatMap(\.messages).filter { $0.attachment != nil }
        var seen = Set<UUID>()
        return (imports + Array(attachments)).filter {
            guard seen.insert($0.id).inserted else { return false }
            guard let file = $0.attachment, file.name.localizedCaseInsensitiveContains(query) || query.isEmpty else {
                return false
            }
            return initial == .images || filter == 2
                ? file.photo != nil : filter != 1 || (prefs.value.favoriteAssets ?? []).contains($0.id)
        }
    }
    private func update(_ id: String, _ info: ProjectInfo) {
        var next = value
        var all = next.projectInfo ?? [:]
        all[id] = info
        next.projectInfo = all
        guard next.fitsProjectBudget else { warning = "设置空间不足，请减少项目资料。"; return }
        prefs.value = next
    }
    private func assign(_ key: String?, _ id: UUID) {
        chats.assignProject(key, to: id)
        refresh += 1
    }
    let navigate: (NestTab) -> Void
    @FocusState private var focused: Bool
    @State private var dictation: DictationSession?
    @State private var photo: PhotosPickerItem?
    @State private var pickPhoto = false
    @State private var attachFile = false
    @State private var detail: String?
    private var field: Binding<String> { active == nil ? $query : $question }

    private func back() {
        focused = false
        dictation?.cancel()
        if active != nil {
            active = nil
            tab = 0
            question = ""
        } else if detail != nil {
            detail = nil; query = ""
        } else {
            close()
        }
    }

    private func header(_ offset: CGFloat, project: String?, section: String?, current: Bool) -> some View {
        let title = project.map { value.info($0).name } ?? section ?? initial.rawValue
        return ZStack {
            HStack(spacing: 5) {
                if let project { value.info(project).symbol(18) }
                Text(title).font(.system(size: 17, weight: .semibold)).lineLimit(1)
            }.padding(.horizontal, 86).offset(x: offset)
                .opacity(max(0, min(1, 2 - offset / (library ? 45 : 70))))
            if current { headerButtons.opacity(coveredByChat ? 0 : 1) }
        }.frame(maxWidth: .infinity).frame(height: 44).padding(.horizontal, 16)
    }

    private var headerButtons: some View {
        HStack {
            RoundControl(icon: UIImage(resource: .sdkChevronLeft), title: "返回") { pan.events.send(.finish) }
                .background(Color(uiColor: Nest.bar), in: Circle())
            Spacer()
            if let active {
                menu(active).hubSurface()
            } else if library {
                HStack(spacing: 8) {
                    attachmentMenu
                    Menu {
                        if initial != .images {
                            Button("查看收藏", systemImage: "star") {
                                filter = 1; query = ""; detail = nil
                            }
                            Button("查看全部", systemImage: "square.grid.2x2") {
                                filter = 3; query = ""; detail = nil
                            }
                        }
                        Button("搜索", systemImage: "magnifyingglass") { focused = true }
                    } label: {
                        Image(uiImage: ChatIcon.ellipsis).frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("资料选项")
                }.padding(.horizontal, 4).hubSurface()
            } else {
                RoundControl(icon: ChatIcon.attachment, title: "新建项目") { editing = ProjectTarget(id: "new") }
                    .accessibilityIdentifier("createProject")
                    .disabled(busy)
            }
        }
    }

    private var attachmentMenu: some View {
        Menu {
            Button("照片", systemImage: "photo") { pickPhoto = true }
            if initial != .images { Button("文件", systemImage: "doc") { attachFile = true } }
            if let id = active {
                Button("新建项目聊天", systemImage: "square.and.pencil") { openChat(id) }
                Menu("移入已有聊天", systemImage: "folder.badge.plus") {
                    ForEach(chats.items.filter { !$0.archived && !$0.messages.isEmpty && $0.projectKey != id }) { c in
                        Button(c.title) { assign(id, c.id) }
                    }
                }
            }
        } label: {
            Image(uiImage: ChatIcon.attachment).frame(width: 44, height: 44)
        }
        .accessibilityLabel(active == nil ? "添加资料" : "项目附件")
    }

    private func listen() {
        let session = DictationSession()
        session.connection = prefs.cloud
        session.done = { [weak session] text, send, error in
            guard dictation === session else { return }
            dictation = nil
            if let error { warning = error; return }
            guard let text else { return }
            field.wrappedValue += text
            if send, let active, !busy { openChat(active, text: question) }
        }
        dictation = session
        Task { await session.start() }
    }

    private func dock(_ offset: CGFloat, project: String?, current: Bool) -> some View {
        let hint = project != nil ? "有问题，随便问" : initial == .projects ? "搜索项目" : "搜索"
        let barOffset = project == nil && initial != .projects ? 0 : offset
        let editing = current && focused
        return VStack(spacing: 16) {
            Group {
                if !current {
                    // The underlay must not own an input focus or mirror the project's draft.
                    HStack(spacing: 0) {
                        Image(uiImage: ChatIcon.search).frame(width: 46, height: 46)
                        Text(query.isEmpty ? hint : query).font(.system(size: 17)).lineLimit(1)
                            .foregroundStyle(Color(uiColor: query.isEmpty ? Nest.placeholder : Nest.ink))
                            .frame(maxWidth: .infinity, alignment: query.isEmpty ? .center : .leading)
                        Image(uiImage: query.isEmpty ? ChatIcon.mic : UIImage(resource: .sdkXCrossed))
                            .frame(width: 46, height: 46)
                    }
                } else if let dictation {
                    DictationBar(session: dictation, accent: accent)
                } else {
                    HStack(spacing: 0) {
                        if active != nil {
                            attachmentMenu.frame(width: 46)
                        } else {
                            Button {
                                focused = true
                            } label: {
                                Image(uiImage: ChatIcon.search).frame(width: 46, height: 46)
                            }.accessibilityLabel("搜索")
                        }
                        if let active, question.isEmpty {
                            Button {
                                openChat(active)
                            } label: {
                                Text(hint).font(.system(size: 17)).foregroundStyle(Color(uiColor: Nest.placeholder))
                                    .frame(maxWidth: .infinity, minHeight: 46).contentShape(Rectangle())
                            }.accessibilityIdentifier("newProjectPrompt")
                        } else {
                            TextField("", text: field, axis: .vertical)
                                .font(.system(size: 17)).lineLimit(1...4).focused($focused)
                                .overlay {
                                    if !focused && field.wrappedValue.isEmpty {
                                        Text(hint).foregroundStyle(Color(uiColor: Nest.placeholder)).allowsHitTesting(false)
                                    }
                                }
                                .accessibilityLabel(hint)
                                .accessibilityIdentifier(active == nil ? "hubSearch" : "newProjectPrompt")
                        }
                        if field.wrappedValue.isEmpty {
                            Button(action: listen) { Image(uiImage: ChatIcon.mic).frame(width: 46, height: 46) }
                                .accessibilityLabel("语音输入")
                        } else if let active {
                            Button {
                                openChat(active, text: question)
                            } label: {
                                Image(uiImage: ChatIcon.send).renderingMode(.template).chatSendButton(accent)
                            }.accessibilityLabel("发送").disabled(busy)
                        } else {
                            Button {
                                query = ""
                            } label: {
                                Image(uiImage: UIImage(resource: .sdkXCrossed)).frame(width: 46, height: 46)
                            }.accessibilityLabel("清空")
                        }
                    }
                }
            }.hubSurface().padding(.horizontal, 20).offset(x: barOffset)
            if !current {
                Color.clear.frame(height: 40)
            } else if !editing {
                HStack(spacing: 20) {
                    hubTab(.home, ChatIcon.homeOutline, "首页")
                    hubTab(.kernel, ChatIcon.face, "Kernel")
                    hubTab(.tools, ChatIcon.moreFilled, "更多")
                }.opacity(coveredByChat ? 0 : 1)
            }
        }
        .padding(.bottom, editing ? 12 : -6)
        .background(
            LinearGradient(
                colors: [.clear, Color(uiColor: Nest.canvas).opacity(0.97), Color(uiColor: Nest.canvas)],
                startPoint: .top, endPoint: .bottom
            ).padding(.top, -45).ignoresSafeArea(edges: .bottom).offset(x: barOffset).allowsHitTesting(false))
    }
    private func hubTab(_ target: NestTab, _ icon: UIImage, _ label: String) -> some View {
        Button {
            dictation?.cancel(); navigate(target)
        } label: {
            Image(uiImage: icon).renderingMode(.template)
                .foregroundStyle(Color(uiColor: target == .tools ? Nest.ink : Nest.tabIcon))
                .frame(width: 66, height: 40)
                .background(target == .tools ? Color(uiColor: Nest.selected) : .clear, in: Capsule())
        }.accessibilityLabel(label).accessibilityIdentifier("hubTab\(target.rawValue)")
    }

    private func layer(project: String?, section: String?) -> some View {
        let current = project == active && section == detail
        return HubLayer(pan: pan, current: current, nested: project != nil || section != nil, back: back) {
            GeometryReader { geo in
                // Reserve equal space above and below the empty state, including the safe areas.
                let top = CGFloat(70)
                let hasTabs = project != nil || (section == nil && initial != .images)
                let tabs: CGFloat = hasTabs ? 58 : 0
                let height = max(0, geo.size.height - 2 * (top + tabs) - geo.safeAreaInsets.top
                    + min(geo.safeAreaInsets.bottom, 40))
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        if project != nil {
                            segments(["聊天", "数据源"], $tab)
                        } else if section == nil && initial != .images {
                            segments(initial == .projects ? ["全部", "你创建的", "与你共享"] : ["推荐", "收藏", "图像", "全部"], $filter)
                        }
                        if busy && !prefs.syncing && (initial == .projects || project != nil) {
                            Button(prefs.status.isEmpty ? "等待同步" : prefs.status) { Task { await prefs.sync() } }
                                .font(.caption).padding(.horizontal, 20).padding(.bottom, 10)
                        }
                        if let project {
                            if tab == 0 { conversations(project, height) }
                            else { sources(project, height) }
                        } else if initial == .projects {
                            projects(height)
                        } else {
                            assets(section, height)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, top).padding(.bottom, 134)
                }
                .id(project == nil ? filter : tab)
                .scrollDismissesKeyboard(.interactively)
                .scrollBounceBehavior(.basedOnSize, axes: .vertical)
                .accessibilityHidden(!current)
                .overlay(alignment: .top) {
                    LinearGradient(
                        colors: [Color(uiColor: Nest.canvas), Color(uiColor: Nest.canvas).opacity(0.92), .clear],
                        startPoint: .top, endPoint: .bottom
                    ).frame(height: 68).ignoresSafeArea(edges: .top).allowsHitTesting(false)
                }
            }
        } header: { offset in
            header(offset, project: project, section: section, current: current)
        } dock: { offset in
            dock(offset, project: project, current: current)
        }
    }

    var body: some View {
        ZStack {
            layer(project: nil, section: nil)
            if let detail { layer(project: nil, section: detail) }
            if let active { layer(project: active, section: detail) }
        }
        .foregroundStyle(Color(uiColor: Nest.ink)).buttonStyle(.plain)
        .onAppear { if !started { started = true; active = initialProject; if library { loadLibrary() } } }
        .onReceive(updates) { refresh += 1 }
        .onDisappear { dictation?.cancel() }
        .sheet(item: $viewing) { message in
            if let image = message.attachment.flatMap({ KernelAttachment($0).photo }) {
                GeneratedViewer(image: image)
            }
        }
        .confirmationDialog(
            "从本机资料空间移除？", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { item in
            Button("移除", role: .destructive) {
                guard let directory else { return }
                do {
                    try FileManager.default.removeItem(at: directory.appending(path: item.id.uuidString + ".json"))
                    imports.removeAll { $0.id == item.id }
                    prefs.value.favoriteAssets?.removeAll { $0 == item.id }
                } catch { warning = "移除失败，请稍后重试。" }
            }
        }
        .onChange(of: active) {
            changedProject?(active)
            focused = false; dictation?.cancel()
        }
        .photosPicker(isPresented: $pickPhoto, selection: $photo, matching: .images)
        .onChange(of: photo) {
            guard let photo else { return }
            Task {
                defer { self.photo = nil }
                guard let data = try? await photo.loadTransferable(type: Data.self),
                    let file = await KernelAttachment.readPhoto(data, live: true)?.payload
                else { warning = "无法读取照片，请尝试其他图片。"; return }
                accept(file)
            }
        }
        .fileImporter(
            isPresented: $attachFile, allowedContentTypes: [.plainText, .pdf, .json, .commaSeparatedText]
        ) { result in
            guard let url = try? result.get() else { return }
            Task {
                guard let file = await KernelAttachment.readFile(url)?.payload else {
                    warning = "请选择可读取的文件。"; return
                }
                accept(file)
            }
        }
        .sheet(item: $editing) { target in
            ProjectEditor(prefs: prefs, key: target.id, instructions: target.promptOnly) { id in
                active = id; tab = 0; question = ""
            }
        }
        .sheet(item: $sharing) { target in
            ProjectSharing(name: value.info(target.id).name, nickname: value.nickname)
        }
        .alert(
            "删除项目？",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            presenting: removing
        ) { id in
            Button("取消", role: .cancel) {}
            Button("删除项目", role: .destructive) { removeProject(id) }
        } message: { id in
            Text("这将删除「\(value.info(id).name)」及其指令和项目资料。聊天记录将保留并移回普通聊天。")
        }
        .alert("无法添加", isPresented: Binding(get: { !warning.isEmpty }, set: { if !$0 { warning = "" } })) {
            Button("好") {}
        } message: {
            Text(warning)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText, .pdf, .json, .commaSeparatedText])
        { result in
            guard let url = try? result.get(), let id = active else { return }
            Task {
                guard let item = await KernelAttachment.readFile(url), let text = item.payload?.text,
                    active == id, !busy
                else { warning = "请选择可提取文字的文件。"; return }
                var info = value.info(id)
                guard item.title.utf16.count <= 255, info.sources.count < 16,
                    text.utf16.count + info.sources.reduce(0, { $0 + $1.text.utf16.count }) <= 24000
                else {
                    warning = "每个项目最多 16 个文件，共 24000 字符。"; return
                }
                info.sources.append(ProjectSource(name: item.title, text: text))
                update(id, info)
            }
        }
    }
    private func segments(_ labels: [String], _ picked: Binding<Int>) -> some View {
        HStack(spacing: 8) {
            ForEach(labels.indices, id: \.self) { i in
                let selected = picked.wrappedValue == i
                Button {
                    picked.wrappedValue = i
                } label: {
                    Text(labels[i]).font(.system(size: 17, weight: selected ? .medium : .regular))
                        .foregroundStyle(selected ? Color(uiColor: Nest.ink) : Color(uiColor: Nest.placeholder))
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal, 16).frame(height: 44)
                        .background(selected ? tile : .clear, in: Capsule())
                }.accessibilityAddTraits(selected ? .isSelected : [])
            }
        }.padding(.horizontal, 16).padding(.bottom, 14)
    }
    private var tile: Color { Color(uiColor: Nest.pair(0xf2f2f2, 0x212121)) }
    private func matches(_ text: String) -> Bool { query.isEmpty || text.localizedCaseInsensitiveContains(query) }
    private func age(_ date: Date?) -> String {
        guard let date else { return "" }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "zh_Hans")
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: Date())
    }
    private func updated(_ id: String) -> Date? {
        chats.items.lazy.filter { !$0.archived && $0.projectKey == id }.map(\.updatedAt).max()
    }
    private func empty(
        _ title: String, _ subtitle: String, _ height: CGFloat, _ image: ImageResource = .sdkFolderDocumentsFinder
    ) -> some View {
        VStack(spacing: 8) {
            Image(image).resizable().scaledToFit().frame(width: 16, height: 16).frame(width: 32, height: 32)
                .background(tile, in: RoundedRectangle(cornerRadius: 9)).padding(.bottom, 6)
            Text(title).font(.system(size: 17, weight: .medium))
            Text(subtitle).font(.system(size: 15)).foregroundStyle(.secondary)
        }.multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: height)
    }
    @ViewBuilder private func projects(_ height: CGFloat) -> some View {
        if filter == 2 {
            empty("暂无共享聊天", "与你共享的项目将显示在这里。", height)
        } else {
            LazyVStack(spacing: 0) {
                let locked = filter == 0 && matches("已锁定聊天")
                let ids = value.projectIDs.filter { matches(value.info($0).name) }
                if locked {
                    NavigationLink(value: HubDocument.locked) {
                        HStack(spacing: 12) {
                            Image(uiImage: ChatIcon.lock).frame(width: 52, height: 52).background(
                                tile, in: RoundedRectangle(cornerRadius: 16))
                            Text("已锁定聊天")
                            Spacer()
                        }.frame(height: 68).padding(.horizontal, 20).contentShape(Rectangle())
                    }
                }
                ForEach(ids, id: \.self) { id in
                    let info = value.info(id)
                    let color =
                        ProjectInfo.colors.indices.contains(info.color) ? ProjectInfo.colors[info.color] : .primary
                    Button {
                        active = id; tab = 0; question = ""
                    } label: {
                        HStack(spacing: 12) {
                            info.symbol(23).frame(width: 52, height: 52)
                                .background(
                                    info.color == 0 ? tile : color.opacity(0.09), in: RoundedRectangle(cornerRadius: 16)
                                )
                            rowText(info.name, age(updated(id)))
                            if info.pinned {
                                Image(.sdkPin).resizable().frame(width: 16, height: 16).foregroundStyle(.secondary)
                            }
                        }
                        .frame(height: 68).padding(.horizontal, 20)
                        .background(Color(uiColor: Nest.canvas))
                        .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("openProject-" + id)
                    .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 18))
                    .contextMenu { projectActions(id, fromList: true) }
                }
                if ids.isEmpty {
                    empty(
                        query.isEmpty ? "暂无项目" : "没有匹配的项目",
                        query.isEmpty ? "点右上角的加号新建项目" : "换个关键词试试。",
                        max(0, height - (locked ? 2 * 68 : 0))
                    )
                }
            }
        }
    }
    private func rowText(_ title: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title).font(.system(size: 17)).lineLimit(1)
            if !subtitle.isEmpty {
                Text(verbatim: subtitle).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
    private func removeProject(_ id: String) {
        guard value.projects?[id] != nil else { return }
        guard !busy else { warning = "请等待项目同步完成后再删除。"; return }
        var next = value
        next.projects?[id] = nil
        next.projectInfo?[id] = nil
        next.bindings = next.bindings?.filter { $0.value != id }
        for chat in chats.items where chat.projectKey == id { assign(nil, chat.id) }
        prefs.value = next
        if active == id { back() }
    }

    @ViewBuilder private func projectActions(_ key: String, fromList: Bool) -> some View {
        let target = ProjectTarget(id: key)
        let pinned = value.info(key).pinned
        if fromList {
            Button("新建项目聊天", image: .sdkPencilSquare) { openChat(key) }
        } else {
            Button("分享", image: .sdkShare) { sharing = target }
        }
        Button(pinned ? "取消置顶" : "置顶", image: pinned ? .sdkUnpin : .sdkPin) {
            var info = value.info(key)
            info.pinned.toggle()
            update(key, info)
        }.disabled(busy)
        if fromList {
            Button("分享", image: .sdkShare) { sharing = target }
            Button("项目设置", image: .sdkSettingsCog) { editing = target }.disabled(busy)
        } else {
            Button("编辑项目", image: .sdkPencil) { editing = target }
            Button("编辑指令", image: .sdkSettingsSlider) { editing = ProjectTarget(id: key, promptOnly: true) }
        }
        Button(fromList ? "删除" : "删除项目", image: .sdkTrashRemove, role: .destructive) {
            removing = key
        }.disabled(busy)
    }

    private func menu(_ key: String) -> some View {
        Menu {
            projectActions(key, fromList: false)
        } label: {
            Image(uiImage: ChatIcon.ellipsis).frame(width: 44, height: 44)
        }.disabled(busy).accessibilityLabel("项目选项")
    }
    private func conversations(_ id: String, _ height: CGFloat) -> some View {
        let list = chats.items.filter {
            $0.projectKey == id && !$0.archived && (!$0.messages.isEmpty || !$0.draft.isEmpty)
        }
        return LazyVStack(alignment: .leading, spacing: 0) {
            if list.isEmpty { empty("暂无聊天", "在下方开始聊天", height, .sdkChat) }
            ForEach(list) { chat in
                Button {
                    openChat(id, thread: chat.id)
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(chat.title).font(.system(size: 17, weight: .medium)).lineLimit(1)
                        Text(chat.messages.first?.text ?? chat.draft).lineLimit(1).foregroundStyle(
                            Color(uiColor: Nest.placeholder))
                    }.frame(maxWidth: .infinity, alignment: .leading).frame(height: 72).contentShape(Rectangle())
                }.accessibilityIdentifier("projectThread-" + chat.id.uuidString)
                .contextMenu {
                    Button("移出项目", systemImage: "folder.badge.minus") { assign(nil, chat.id) }
                }
            }
        }.padding(.horizontal, 24).id(refresh)
    }
    private func sources(_ id: String, _ height: CGFloat) -> some View {
        let info = value.info(id)
        return VStack(spacing: 8) {
            if info.sources.isEmpty {
                HStack(spacing: -2) {
                    ForEach(0..<3) { index in
                        let logos: [ImageResource] = [.hubSlack, .prefDrive, .sdkPaperclip]
                        Image(logos[index]).renderingMode(index == 2 ? .template : .original)
                            .resizable().scaledToFit().foregroundStyle(.secondary)
                            .frame(width: index == 2 ? 20 : 24, height: 24)
                            .frame(width: 36, height: 36)
                            .background(Color(uiColor: Nest.bar), in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(.secondary.opacity(0.2)))
                            .rotationEffect(.degrees(Double(index - 1) * 10))
                            .offset(y: index == 1 ? -4 : 0).zIndex(index == 1 ? 1 : 0)
                    }
                }.accessibilityHidden(true).padding(.bottom, 4)
                Text("为 ChatGPT 提供更多背景信息").font(.system(size: 17, weight: .medium))
            } else {
                ForEach(info.sources.indices, id: \.self) { i in
                    HStack {
                        NavigationLink(value: HubDocument.source(info.sources[i].text)) {
                            Label(info.sources[i].name, systemImage: "doc.text").lineLimit(1)
                        }
                        Spacer()
                        Button("移除", systemImage: "trash", role: .destructive) {
                            var next = info; next.sources.remove(at: i); update(id, next)
                        }.labelStyle(.iconOnly).disabled(busy)
                    }.frame(height: 54)
                }
            }
            Text("上传文件，为 ChatGPT 提供项目的更多背景信息。文件正文将随项目聊天发送并存入版本历史。")
                .font(.system(size: 15)).foregroundStyle(.secondary).multilineTextAlignment(.center).lineSpacing(2)
            Button {
                importing = true
            } label: {
                Text("添加").fontWeight(.medium).foregroundStyle(Color(uiColor: Nest.canvas)).padding(.horizontal, 20)
                    .frame(height: 40)
                    .background(Color(uiColor: Nest.ink), in: Capsule())
            }.padding(.top, 8).disabled(busy)
        }.frame(maxWidth: .infinity).padding(.horizontal, 24)
            .frame(minHeight: info.sources.isEmpty ? height : 0)
    }

    private func assets(_ detail: String?, _ height: CGFloat) -> some View {
        let files = entries.sorted { ($0.sentAt ?? .distantPast) > ($1.sentAt ?? .distantPast) }
        let folders = value.projectIDs.filter { matches(value.info($0).name) }
        return LazyVStack(alignment: .leading, spacing: 0) {
            if initial == .images || filter == 2 {
                Text("参考图像").fontWeight(.medium).padding(.vertical, 9)
                Button {
                    pickPhoto = true
                } label: {
                    Label("添加参考图像", systemImage: "plus").padding(.horizontal, 14).frame(height: 40).hubSurface()
                }
                let references = files.filter { $0.author == .user }
                if !references.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack { ForEach(references) { thumbnail($0).frame(width: 82, height: 102) } }
                    }.padding(.top, 12)
                }
                Text("你的作品").fontWeight(.medium).padding(.top, 36).padding(.bottom, 10)
                let works = files.filter { $0.author == .assistant }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible())], spacing: 16) {
                    ForEach(works) { thumbnail($0) }
                }
                if works.isEmpty { noFiles }
            } else if filter == 3 {
                if detail != "你的资料" {
                    if detail == nil { section("文件夹") }
                    ForEach(Array(folders.prefix(detail == nil ? 3 : folders.count)), id: \.self) { id in
                        Button {
                            active = id; tab = 1; question = ""
                        } label: {
                            HStack(spacing: 16) {
                                Image(.sdkFolderDocumentsFinder).assetIcon()
                                rowText(value.info(id).name, age(updated(id)))
                            }.frame(height: 66).contentShape(Rectangle())
                        }
                        .accessibilityIdentifier((detail == nil ? "recentFolder-" : "folder-") + id)
                    }
                    if folders.isEmpty {
                        Text("暂无文件夹").foregroundStyle(.secondary).padding(.vertical, 12)
                            .frame(maxWidth: detail == nil ? nil : .infinity, minHeight: detail == nil ? 0 : height)
                    }
                }
                if detail != "文件夹" {
                    if detail == nil { section("你的资料").padding(.top, 24) }
                    ForEach(Array(files.prefix(detail == nil ? 3 : files.count))) { assetRow($0) }
                    if files.isEmpty { noFiles.frame(maxWidth: detail == nil ? nil : .infinity, minHeight: detail == nil ? 0 : height) }
                }
                if detail == nil && query.isEmpty {
                    NavigationLink(value: HubDocument.drive) {
                        heading("Google Drive")
                    }.padding(.top, 24)
                }
            } else {
                ForEach(files) { assetRow($0) }
                if files.isEmpty { noFiles.frame(maxWidth: .infinity, minHeight: height) }
            }
        }.padding(.horizontal, 20)
    }
    private var noFiles: some View { Text("暂无匹配的资料").foregroundStyle(.secondary).padding(.vertical, 12) }
    private func heading(_ label: String) -> some View {
        HStack(spacing: 5) {
            Text(label).fontWeight(.medium)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold))
        }.frame(height: 40)
    }
    private func section(_ label: String) -> some View {
        Button { detail = label } label: { heading(label) }
    }
    private func favorite(_ message: Message) {
        let ids = prefs.value.favoriteAssets ?? []
        prefs.value.favoriteAssets = ids.contains(message.id) ? ids.filter { $0 != message.id } : ids + [message.id]
    }
    private func assetRow(_ message: Message) -> some View {
        let file = message.attachment!
        let pdf = file.name.lowercased().hasSuffix(".pdf")
        let starred = (value.favoriteAssets ?? []).contains(message.id)
        return Button {
            open(nil, nil, "", file)
        } label: {
            HStack(spacing: 16) {
                Image(uiImage: file.photo != nil ? ChatIcon.photo : UIImage(resource: .sdkFile))
                    .renderingMode(.template).foregroundStyle(file.photo != nil ? Color.primary : pdf ? .red : .blue)
                    .assetIcon()
                rowText(file.name, age(message.sentAt))
            }.frame(height: 66).contentShape(Rectangle())
        }.contextMenu {
            Button(starred ? "取消收藏" : "收藏", systemImage: starred ? "star.slash" : "star") { favorite(message) }
            Button("用于新聊天", systemImage: "plus") { open(nil, nil, "", file) }
            if imports.contains(where: { $0.id == message.id }) {
                Button("从资料空间移除", systemImage: "trash", role: .destructive) { deleting = message }
            }
        }
    }
    private func thumbnail(_ message: Message) -> some View {
        let file = message.attachment!
        return Button {
            viewing = message
        } label: {
            Color.clear.aspectRatio(4 / 5, contentMode: .fit).overlay {
                if let image = KernelAttachment(file).photo {
                    Image(uiImage: image).resizable().scaledToFill()
                }
            }.clipShape(RoundedRectangle(cornerRadius: 22))
        }.accessibilityLabel(file.name).contextMenu {
            Button((value.favoriteAssets ?? []).contains(message.id) ? "取消收藏" : "收藏", systemImage: "star") {
                favorite(message)
            }
            Button("用于新聊天", systemImage: "plus") { open(nil, nil, "", file) }
            if imports.contains(where: { $0.id == message.id }) {
                Button("从资料空间移除", systemImage: "trash", role: .destructive) { deleting = message }
            }
        }
    }
}

private extension View {
    func hubSurface() -> some View {
        background(Color(uiColor: Nest.bar).opacity(0.88), in: Capsule())
            .background(.thinMaterial, in: Capsule())
            .shadow(color: .black.opacity(0.085), radius: 18, y: 4)
    }
    func assetIcon() -> some View {
        frame(width: 40, height: 40).background(Color(uiColor: Nest.bar), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.secondary.opacity(0.19)))
    }
}

// The explanation and text share one scroll position. Insets also keep the caret
// reachable when the keyboard changes the sheet's height.
private struct ProjectPrompt: UIViewControllerRepresentable {
    @Binding var text: String
    @Binding var editing: Bool
    let hint: String

    // Opening the editor starts a new edit. Changing the sheet height only
    // changes the reading area and must never bring a dismissed keyboard back.
    final class Controller: UIViewController {
        let viewport = Viewport()
        private var opened = false

        override func loadView() { view = viewport }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            guard !opened else { return }
            opened = true
            let field = viewport.field
            guard !field.isFirstResponder, !field.isTracking, !field.isDecelerating else { return }
            field.selectedRange = NSRange(location: field.textStorage.length, length: 0)
            field.becomeFirstResponder()
        }
    }

    // Only the text scrolls. The crop and both fades stay in the sheet's coordinates,
    // including during interactive keyboard dismissal and detent changes.
    final class Viewport: UIView {
        let field = Field()
        private let fade = CAGradientLayer()
        private var lastSize = CGSize.zero
        private var wasEditing = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            clipsToBounds = true
            addSubview(field)
            layer.mask = fade
        }
        required init?(coder: NSCoder) { fatalError() }

        override func layoutSubviews() {
            super.layoutSubviews()
            let editing = field.isFirstResponder
            guard bounds.width > 48, bounds.height > 0, lastSize != bounds.size || wasEditing != editing else { return }
            let firstLayout = lastSize == .zero
            let offset = field.contentOffset.y
            let atEnd =
                offset > 0 && offset >= field.contentSize.height + field.contentInset.bottom - field.bounds.height - 2
            lastSize = bounds.size
            wasEditing = editing
            field.frame = bounds
            field.contentInset.bottom = editing ? 81 : 115
            field.verticalScrollIndicatorInsets.bottom = field.contentInset.bottom
            field.layoutCaption()
            field.layoutIfNeeded()
            if !field.isTracking && !field.isDecelerating {
                if firstLayout || offset <= 0 {
                    field.contentOffset = .zero
                } else if atEnd {
                    // Keep the last line above Save while the keyboard and the sheet move.
                    field.contentOffset.y = max(0, field.contentSize.height + field.contentInset.bottom - bounds.height)
                }
            }

            let h = bounds.height
            let top = min(76, h * 0.35)
            let bottom = min(editing ? 114 : 148, h * 0.60)
            // Use a smooth curve with a shallow tail below the save button.
            let stops: [(CGFloat, CGFloat)] = [
                (0, 0.16), (top * 0.30, 0.19), (top * 0.48, 0.26), (top * 0.60, 0.39),
                (top * 0.74, 0.66), (top * 0.86, 0.89), (top * 0.94, 0.98), (top, 1),
                (h - bottom, 1), (h - bottom * 0.93, 0.98), (h - bottom * 0.85, 0.91),
                (h - bottom * 0.75, 0.73), (h - bottom * 0.65, 0.47), (h - bottom * 0.55, 0.31),
                (h - bottom * 0.45, 0.245), (h - bottom * 0.25, 0.23), (h, 0.19),
            ]
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            fade.frame = bounds
            fade.locations = stops.map { NSNumber(value: Double($0.0 / h)) }
            fade.colors = stops.map { UIColor.black.withAlphaComponent($0.1).cgColor }
            CATransaction.commit()
        }
    }

    final class Field: UITextView, UITextViewDelegate {
        let note = UILabel()
        let divider = UIView()
        var didEdit: ((String) -> Void)?
        var focusChanged: ((Bool) -> Void)?
        func textViewDidBeginEditing(_ textView: UITextView) { focusChanged?(true) }
        func textViewDidEndEditing(_ textView: UITextView) { focusChanged?(false) }
        func layoutCaption() {
            let w = bounds.width - 48
            let h = ceil(note.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude)).height)
            note.frame = CGRect(x: 24, y: 68, width: w, height: h)
            divider.frame = CGRect(x: 24, y: 94 + h, width: w, height: 0.5)
            if textContainerInset.top != 116 + h {
                textContainerInset = UIEdgeInsets(top: 116 + h, left: 24, bottom: 0, right: 24)
            }
        }
        func textViewDidChange(_ textView: UITextView) {
            didEdit?(textView.text)
        }
    }
    func makeUIViewController(context: Context) -> Controller {
        let controller = Controller()
        let field = controller.viewport.field
        field.backgroundColor = .clear
        field.font = .systemFont(ofSize: 17.5)
        field.textColor = Nest.ink
        field.textContainer.lineFragmentPadding = 0
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 1.2
        field.text = text
        field.textStorage.addAttribute(
            .paragraphStyle, value: paragraph, range: NSRange(location: 0, length: field.textStorage.length))
        field.typingAttributes[.paragraphStyle] = paragraph
        field.accessibilityLabel = "项目指令"
        field.delegate = field
        field.didEdit = { text = $0 }
        field.focusChanged = { [weak field] active in
            editing = active
            field?.superview?.setNeedsLayout()
        }
        field.keyboardDismissMode = .interactive
        field.alwaysBounceVertical = true
        field.contentInsetAdjustmentBehavior = .never
        field.contentInset.bottom = 115
        field.verticalScrollIndicatorInsets = UIEdgeInsets(top: 70, left: 0, bottom: 120, right: 0)
        field.note.numberOfLines = 0
        field.note.textColor = Nest.placeholder
        field.note.font = .systemFont(ofSize: 17)
        let caption = NSMutableParagraphStyle()
        caption.lineSpacing = 2
        field.note.attributedText = NSAttributedString(string: hint, attributes: [.paragraphStyle: caption])
        field.divider.isUserInteractionEnabled = false
        field.divider.backgroundColor = .quaternaryLabel
        field.addSubview(field.note)
        field.addSubview(field.divider)
        return controller
    }
    func updateUIViewController(_ controller: Controller, context: Context) {
        let field = controller.viewport.field
        if text != field.text && field.markedTextRange == nil { field.text = text }
    }
}

private struct ProjectSharing: View {
    let name: String
    let nickname: String
    @Environment(\.dismiss) private var dismiss
    private var tile: Color { Color(uiColor: Nest.pair(0xf2f2f2, 0x212121)) }
    var body: some View {
        VStack(spacing: 24) {
            Text("共享项目").font(.headline).frame(maxWidth: .infinity).frame(height: 44)
                .overlay(alignment: .trailing) {
                    RoundControl(icon: UIImage(resource: .sdkXCrossed), title: "关闭") { dismiss() }
                }
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    TextField("通过电子邮件邀请", text: .constant("")).disabled(true)
                        .padding(.horizontal, 12).frame(height: 50).background(
                            tile, in: RoundedRectangle(cornerRadius: 12))
                    Text("访问权限适用对象").font(.system(size: 13)).foregroundStyle(.secondary).padding(.top, 4)
                    HStack(spacing: 12) {
                        Image(.sdkLockKeyHole)
                        Text("仅限自己").fontWeight(.medium)
                    }
                    HStack(spacing: 12) {
                        Text(String(nickname.prefix(1))).font(.caption).foregroundStyle(.white)
                            .frame(width: 24, height: 24).background(
                                Color(red: 0.45, green: 0.09, blue: 0.07), in: Circle())
                        Text(nickname + "（你）").fontWeight(.medium)
                        Spacer()
                        Text("所有者")
                    }
                }
            }
            HStack(spacing: 12) {
                Image(.sdkInfo).foregroundStyle(.secondary)
                Text("小窝暂不支持邀请协作者。分享时只发送项目名称，不包含聊天、指令或文件。")
                    .font(.system(size: 13)).foregroundStyle(.secondary).lineSpacing(3)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }.padding(12).background(tile, in: RoundedRectangle(cornerRadius: 16))
            ShareLink(item: name) {
                HStack {
                    Image(.sdkShare); Text("分享项目名称").fontWeight(.medium)
                }
                .frame(maxWidth: .infinity).frame(height: 56).foregroundStyle(Color(uiColor: Nest.canvas))
                .background(Color(uiColor: Nest.ink), in: Capsule())
            }
        }.padding(16).buttonStyle(.plain).foregroundStyle(Color(uiColor: Nest.ink))
            .presentationBackground(Color(uiColor: Nest.bar))
    }
}

// Keep the text legible through the edge blur. The opacity mask controls the fade separately.
private struct ProjectEdgeGlass: UIViewRepresentable {
    final class Glass: UIVisualEffectView {
        private var animator: UIViewPropertyAnimator?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            animator?.stopAnimation(true)
            animator = nil
            effect = nil
            guard window != nil, !UIAccessibility.isReduceTransparencyEnabled else { return }
            let transition = UIViewPropertyAnimator(duration: 1, curve: .linear) { [weak self] in
                self?.effect = UIBlurEffect(style: .systemUltraThinMaterial)
            }
            transition.pausesOnCompletion = true
            transition.pauseAnimation()
            transition.fractionComplete = 0.10
            animator = transition
        }
    }
    func makeUIView(context: Context) -> Glass {
        let glass = Glass(effect: nil)
        glass.isUserInteractionEnabled = false
        return glass
    }
    func updateUIView(_ view: Glass, context: Context) {}
}

private struct ProjectSaveStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.72 : 1)
    }
}

struct ProjectEditor: View {
    @ObservedObject var prefs: PreferenceStore
    let key: String
    let instructions: Bool
    let saved: (String) -> Void
    @State private var info: ProjectInfo
    @State private var prompt: String
    @State private var picker = false
    @State private var overflow = false
    @State private var symbol = 0
    @State private var tint = 0
    @Environment(\.dismiss) private var dismiss
    init(prefs: PreferenceStore, key: String, instructions: Bool, saved: @escaping (String) -> Void) {
        self.prefs = prefs; self.key = key; self.instructions = instructions; self.saved = saved
        _info = State(initialValue: key == "new" ? ProjectInfo() : prefs.value.info(key))
        _prompt = State(initialValue: prefs.value.projects?[key] ?? "")
    }
    private var name: String { info.name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool {
        (key != "new" || prefs.value.projectIDs.count < 100) && !name.isEmpty && name.unicodeScalars.count <= 48
            && name.rangeOfCharacter(from: .controlCharacters) == nil && prompt.utf16.count <= 6000
            && !prefs.value.projectIDs.contains { $0 != key && prefs.value.info($0).name == name }
            && (key == "new" || info != prefs.value.info(key) || prompt != prefs.value.projects?[key])
    }
    private var sheetTitle: String { instructions ? "指令" : key == "new" ? "新建项目" : "编辑项目" }
    private var canSave: Bool { valid && !prefs.syncing && prefs.conflict == nil }
    private func save() {
        guard canSave else { return }
        var value = prefs.value
        let id = key == "new" ? UUID().uuidString.lowercased() : key
        info.name = name
        var projects = value.projects ?? [:], all = value.projectInfo ?? [:]
        projects[id] = prompt; all[id] = info
        value.projects = projects; value.projectInfo = all
        guard value.fitsProjectBudget else { overflow = true; return }
        prefs.value = value
        if key == "new" { saved(id) }
        dismiss()
    }
    private func choice(_ label: String, _ detail: String, _ selected: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 17))
            Text(detail).font(.system(size: 15)).foregroundStyle(Color(uiColor: Nest.ink).opacity(0.65)).lineSpacing(2)
        }.padding(.horizontal, 16).padding(.vertical, 13).frame(maxWidth: .infinity, alignment: .leading)
            .overlay(
                RoundedRectangle(cornerRadius: 16).strokeBorder(
                    selected ? Color(uiColor: Nest.accent) : .secondary.opacity(0.25), lineWidth: selected ? 1.6 : 1))
    }
    private let hint = "要求 ChatGPT 专注于某个话题，或在此项目中使用特定的风格进行回复。"
    private static let half = PresentationDetent.fraction(0.486)
    @State private var detent = ProjectEditor.half
    @State private var editingPrompt = false
    @FocusState private var editingName: Bool

    private var saveButton: some View {
        Button(action: save) {
            Text("保存").font(.system(size: 17, weight: .medium))
                .foregroundStyle(canSave ? Color(uiColor: Nest.canvas) : .white)
                .frame(maxWidth: .infinity).frame(height: 52)
                .background(canSave ? Color(uiColor: Nest.ink) : Color(white: 0.49).opacity(0.97), in: Capsule())
        }.buttonStyle(ProjectSaveStyle()).disabled(!canSave)
    }
    private var promptSheet: some View {
        GeometryReader { geo in
            let compact = detent != .large && !editingPrompt
            ZStack {
                ProjectPrompt(text: $prompt, editing: $editingPrompt, hint: hint)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .overlay {
                        ProjectEdgeGlass().mask {
                            VStack(spacing: 0) {
                                LinearGradient(
                                    colors: [
                                        .black.opacity(0.95), .black.opacity(0.86), .black.opacity(0.65),
                                        .black.opacity(0.18), .clear,
                                    ],
                                    startPoint: .top, endPoint: .bottom
                                ).frame(height: 65)
                                Spacer()
                                LinearGradient(
                                    colors: [
                                        .clear, .black.opacity(0.08), .black.opacity(0.48), .black.opacity(0.82),
                                        .black.opacity(0.72), .black.opacity(0.5), .black.opacity(0.45),
                                    ],
                                    startPoint: .top, endPoint: .bottom
                                ).frame(height: editingPrompt ? 112 : 146)
                            }
                        }.allowsHitTesting(false)
                    }
                VStack(spacing: 0) {
                    Text(sheetTitle).font(.headline).frame(maxWidth: .infinity).frame(height: 44)
                        .overlay(alignment: .trailing) {
                            Button {
                                dismiss()
                            } label: {
                                Image(uiImage: UIImage(resource: .sdkXCrossed)).renderingMode(.template)
                                    .frame(width: 44, height: 44)
                                    .background(
                                        compact ? Color.primary.opacity(0.035) : Color(uiColor: Nest.bar), in: Circle()
                                    )
                                    .shadow(color: .black.opacity(compact ? 0 : 0.10), radius: 16, y: 4)
                            }.accessibilityLabel("关闭")
                        }.padding(.horizontal, 16).padding(.top, 16)
                    Spacer(minLength: 0)
                    if prompt.utf16.count > 6000 {
                        Text("指令最多 6000 个字符").foregroundStyle(.red).background(.regularMaterial)
                    }
                    saveButton.padding(.horizontal, 32).padding(
                        .bottom, editingPrompt || geo.size.height < 340 ? 16 : 50)
                }
            }
            .background(compact ? Color.clear : Color(uiColor: Nest.bar))
        }.ignoresSafeArea(.container, edges: .bottom)
            .presentationDetents([Self.half, .large], selection: $detent)
            .presentationContentInteraction(.scrolls)
            .presentationDragIndicator(.visible)
    }
    var body: some View {
        Group {
            if instructions { promptSheet } else { nameSheet }
        }.buttonStyle(.plain).foregroundStyle(Color(uiColor: Nest.ink))
            .alert("设置空间不足，请减少项目资料。", isPresented: $overflow) { Button("好") {} }
            .sheet(isPresented: $picker) { iconPicker }
    }

    private var instructionField: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(hint)
                .foregroundStyle(.secondary).lineSpacing(3)
            Divider()
            TextEditor(text: $prompt).scrollContentBackground(.hidden).padding(.horizontal, -4)
                .font(.system(size: 17)).accessibilityLabel("项目指令").frame(minHeight: 110)
            if prompt.utf16.count > 6000 { Text("指令最多 6000 个字符").foregroundStyle(.red) }
        }
    }
    private var nameSheet: some View {
        VStack(spacing: 18) {
            Text(sheetTitle).font(.headline).frame(maxWidth: .infinity).frame(height: 44)
                .overlay(alignment: .trailing) {
                    RoundControl(icon: UIImage(resource: .sdkXCrossed), title: "关闭") { dismiss() }
                }.padding(.horizontal, 16).padding(.top, 16)
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Button {
                            symbol = ProjectInfo.icons.indices.contains(info.icon) ? info.icon : 0
                            tint = ProjectInfo.colors.indices.contains(info.color) ? info.color : 0
                            picker = true
                        } label: {
                            info.glyph.frame(width: 36, height: 44).contentShape(Rectangle())
                        }.accessibilityLabel("选择图标")
                        TextField("项目名称", text: $info.name).focused($editingName).accessibilityIdentifier("projectName")
                    }.padding(.horizontal, 8).frame(height: 46)
                        .background(
                            Color(uiColor: Nest.pair(0xe8e8ea, 0x2b2b2e)), in: RoundedRectangle(cornerRadius: 10)
                        )
                        .padding(.horizontal, 4)
                    Text("记忆").font(.system(size: 15)).foregroundStyle(.secondary).padding(.leading, 4).padding(
                        .top, 8)
                    choice("默认记忆", "此项目可访问外部聊天的记忆，反之亦然。", true)
                    choice("仅限项目记忆", "此项目只能访问其自身记忆。小窝暂不支持隔离项目记忆。", false)
                        .accessibilityAddTraits(.isStaticText)
                    if key == "new" { instructionField.padding(.top, 18) }
                }.padding(.horizontal, 16)
            }.scrollDismissesKeyboard(.interactively)
            saveButton.padding(.horizontal, 20).padding(.bottom, 16)
        }.presentationBackground(Color(uiColor: Nest.bar))
            .onAppear { editingName = key != "new" }
    }
    private var iconPicker: some View {
        VStack(spacing: 0) {
            HStack {
                Button("取消") { picker = false }.frame(width: 66, height: 44).hubSurface()
                Spacer()
                Text("选择图标").font(.headline)
                Spacer()
                Button("完成") {
                    info.icon = symbol; info.color = tint; picker = false
                }.frame(width: 66, height: 44).hubSurface()
            }.padding(.horizontal, 16).padding(.top, 16)
            ScrollView {
                ProjectGlyph(index: symbol, size: 60)
                    .foregroundStyle(ProjectInfo.colors[tint]).frame(height: 122)
                HStack(spacing: 0) {
                    ForEach(ProjectInfo.colors.indices, id: \.self) { i in
                        if i > 0 { Spacer(minLength: 2) }
                        Button {
                            tint = i
                        } label: {
                            Circle().fill(ProjectInfo.colors[i]).frame(maxWidth: 40, maxHeight: 40)
                                .overlay(
                                    Circle().strokeBorder(Color(uiColor: Nest.canvas), lineWidth: tint == i ? 4 : 0)
                                        .padding(5))
                        }.accessibilityLabel(["默认", "红色", "橙色", "黄色", "绿色", "蓝色", "紫色"][i])
                    }
                }.frame(height: 40)
                Divider().padding(.vertical, 26.5)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 17.6667) {
                    ForEach(ProjectInfo.icons.indices, id: \.self) { i in
                        Button {
                            symbol = i
                        } label: {
                            ProjectGlyph(index: i, size: 36)
                                .foregroundStyle(symbol == i ? Color.secondary : Color.primary).frame(
                                    width: 44, height: 44
                                ).contentShape(Rectangle())
                        }.accessibilityLabel(ProjectInfo.iconNames[i]).accessibilityAddTraits(
                            symbol == i ? .isSelected : [])
                    }
                }
            }.padding(.horizontal, 20)
        }.buttonStyle(.plain).foregroundStyle(Color(uiColor: Nest.ink))
    }
}
