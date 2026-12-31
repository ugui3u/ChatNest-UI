import SwiftUI

enum ToolCard: String, CaseIterable, Identifiable {
    case codex = "Codex", projects = "项目", library = "资料空间", images = "图像", tasks = "定时任务"
    case plugins = "插件", customize = "自定义", finances = "财务", sites = "站点", usage = "用量"
    var id: String { rawValue }
}

enum NestTab: Int { case home, kernel, tools }

@MainActor
final class Workspace: ObservableObject {
    @Published var tab = NestTab.home {
        didSet { defaults?.set(tab.rawValue, forKey: "lastTab") }
    }
    @Published var general: GeneralOptions {
        didSet {
            if let data = try? JSONEncoder().encode(general) {
                defaults?.set(data, forKey: "generalOptions")
            }
            if general.autocorrect != oldValue.autocorrect || general.predictions != oldValue.predictions
                || general.haptics != oldValue.haptics {
                updateInput?()
            }
        }
    }
    var updateInput: (() -> Void)?
    var initialTab: NestTab {
        switch general.start {
        case .last:
            let previous = defaults?.integer(forKey: "lastTab") ?? 0
            // Older builds had a dedicated usage tab.
            return previous == 4 ? .tools : NestTab(rawValue: previous) ?? .home
        case .kernel: return .kernel
        case .chat, .codex: return .home
        }
    }
    @Published var order: [ToolCard] { didSet { defaults?.set(order.map(\.rawValue), forKey: "cardOrder") } }
    @Published var sortingTools = false {
        didSet {
            if sortingTools { query = "" }
            refresh?()
        }
    }
    func moveTool(_ card: ToolCard, to index: Int) {
        guard order.indices.contains(index), let old = order.firstIndex(of: card), index != old else { return }
        var next = order
        next.remove(at: old)
        next.insert(card, at: index)
        order = next
    }
    @Published var pinned: ToolCard? { didSet { defaults?.set(pinned?.rawValue, forKey: "pinnedCard"); refresh?() } }
    @Published var name: String { didSet { defaults?.set(name, forKey: "assistantName"); refresh?() } }
    @Published var modern: Bool { didSet { defaults?.set(modern, forKey: "modern"); refresh?() } }
    @Published var theme: Int { didSet { defaults?.set(theme, forKey: "theme"); refresh?() } }
    @Published var chatAccent: ChatAccent {
        didSet {
            defaults?.set(chatAccent.id, forKey: "chatAccent")
            refresh?()
        }
    }
    @Published var animated: Bool { didSet { defaults?.set(animated, forKey: "animate") } }
    @Published var draft = ""
    @Published var messages = Samples.kernel
    @Published var thinking = false
    @Published var pending: KernelAttachment?
    private(set) var sentAttachments: [UUID: KernelAttachment] = [:]
    @Published var query = ""
    @Published var projects: [String] = []
    @Published var insets = UIEdgeInsets.zero
    @Published var keyboardUp = false
    @Published var preferences: PreferenceStore
    @Published var connection: HarnessConnection?
    @Published var kernelState = ReplyState()
    @Published var kernelError: String?
    var activate: ((HarnessConnection?) -> Void)?
    var kernelReply: (([Message]) -> ReplyStream)?
    var kernelTask: Task<Void, Never>?
    var canAttach: () -> Bool = { false }
    var saveChat: (() -> Void)?
    @Published var sessionURL: URL?
    // Navigation is local to this device and service, separate from portable chat backups.
    private var locationKey: String? { sessionURL.map { "nest.page." + $0.lastPathComponent } }
    func rememberThread(_ record: ThreadRecord) {
        guard let key = locationKey else { return }
        let id = record.messages.isEmpty || record.archived ? "" : record.id.uuidString
        if defaults?.string(forKey: key) != id { defaults?.set(id, forKey: key) }
    }
    func previousThread(in chats: [ThreadRecord]) -> UUID? {
        guard general.start == .last, let key = locationKey else { return nil }
        if let stored = defaults?.string(forKey: key) { return UUID(uuidString: stored) }
        // Older versions didn't store a selection. Use the latest active conversation once.
        return chats.filter { !$0.archived && !$0.messages.isEmpty }.max { $0.updatedAt < $1.updatedAt }?.id
    }
    func rememberHub(_ card: ToolCard?, project: String? = nil) {
        guard let key = locationKey else { return }
        defaults?.set(card?.rawValue, forKey: key + ".hub")
        defaults?.set(project, forKey: key + ".project")
    }
    var previousHub: (ToolCard, String?)? {
        guard general.start == .last, let key = locationKey,
              let name = defaults?.string(forKey: key + ".hub"), let card = ToolCard(rawValue: name),
              [.projects, .library, .images, .usage].contains(card) else { return nil }
        let project = defaults?.string(forKey: key + ".project")
        return (card, project.flatMap { preferences.value.projects?[$0] != nil ? $0 : nil })
    }
    @Published var backupProblem: String?
    @Published var folderBackupEnabled = false
    var savedArchive: SessionArchive?
    var backupFolder: ((URL?) throws -> Void)?
    let backupQueue = DispatchQueue(label: "ChatNest.backups", qos: .utility)
    var restoreBackup: ((Data) throws -> Int)?
    var lastAddress: String { defaults?.string(forKey: "nest.host") ?? "http://127.0.0.1:8787" }
    var profile: (() -> Void)?
    var refresh: (() -> Void)?
    var drawer: (() -> Void)?
    @Published var dictation: DictationSession?
    var dictate: (() -> Void)?
    var settings: (() -> Void)?
    var choose: ((ToolCard) -> Void)?
    var notice: ((String) -> Void)?
    let defaults: UserDefaults?

    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        general = defaults?.data(forKey: "generalOptions").flatMap {
            try? JSONDecoder().decode(GeneralOptions.self, from: $0)
        } ?? GeneralOptions()
        preferences = PreferenceStore(defaults: defaults)
        let saved = defaults?.stringArray(forKey: "cardOrder")?.compactMap(ToolCard.init(rawValue:)) ?? []
        var seen = Set<ToolCard>()
        order = (saved + ToolCard.allCases).filter { seen.insert($0).inserted }
        pinned = defaults?.string(forKey: "pinnedCard").flatMap(ToolCard.init(rawValue:))
        name = defaults?.string(forKey: "assistantName") ?? "Kernel"
        modern = defaults?.object(forKey: "modern") as? Bool ?? true
        animated = defaults?.object(forKey: "animate") as? Bool ?? true
        theme = defaults?.integer(forKey: "theme") ?? 0
        let savedAccent = defaults?.string(forKey: "chatAccent")
        chatAccent = ChatAccent.choices.first { $0.id == savedAccent } ?? .black
    }

    var matches: [ToolCard] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return order.filter { term.isEmpty || $0.rawValue.localizedCaseInsensitiveContains(term) }
    }

    func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (!text.isEmpty || pending != nil), !thinking else { return }
        if connection != nil && pending != nil &&
            (pending?.payload == nil || !canAttach()) {
            kernelError = "当前模型不支持该附件，请更换模型或移除附件。"
            return
        }
        let file = connection == nil ? nil : pending?.payload
        var message = Message(.user, text.isEmpty ? file?.prompt ?? "" : text)
        message.attachment = file
        let attached = pending != nil
        sentAttachments[message.id] = pending
        pending = nil
        messages.append(message)
        draft = ""
        thinking = true
        if connection != nil || text == SearchDemo.command { streamKernel(); return }
        kernelTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(850))
            guard let self, !Task.isCancelled else { return }
            let answer =
                attached
                ? "附件仅在本地预览，本次没有上传或分析内容。"
                : text.contains("你好") ? "你好呀，我是\(name)！今天有什么想聊的？" : "收到啦。\n\n我们可以先把想法拆成两三件小事，挑最想做的一件开始。"
            messages.append(Message(.assistant, answer))
            thinking = false
        }
    }
}

extension Samples {
    static let kernel: [Message] = [
        Message(.assistant, "下午好。今晚要不要把观星计划接着做完？"),
        Message(.user, "好呀！"),
        Message(.assistant, "那就先选好位置。🌙"),
        Message(.assistant, "找一个视野开阔、没有路灯直射的地方。刚到时，给眼睛一点时间适应黑暗。"),
        Message(.assistant, "带上星图、手电筒和一件外套。看星图的时候可以把屏幕亮度调低，先从熟悉的星座开始，再慢慢找那些暗一点的星。\n\n遇到多云的天气，也可以把云缝里看见的几颗亮星画下来。"),
        Message(.user, "那我应该从哪一颗开始找呢？"),
        Message(.assistant, "可以试试北极星。先认出北斗七星，找到勺口的两颗星。✨"),
        Message(.user, "我找到啦"),
        Message(.assistant, "好！沿着勺口的方向往外看。"),
        Message(.assistant, "把两颗星之间的距离想成一把小尺子，沿着这条线往外量五次，附近那颗亮星就是北极星。\n\n把它的位置记下来，过一会儿再看看，其他星星都在慢慢绕着它转。🌌"),
    ]
}

extension ChatController {
    func configureWorkspace() {
        extra.safeAreaRegions = []
        extra.view.isHidden = true
        extra.view.backgroundColor = Nest.canvas
        composer.chatAccent = workspace.chatAccent
        effort.chatAccent = workspace.chatAccent
        workspace.updateInput = { [weak self] in
            guard let self else { return }
            let options = self.workspace.general
            self.composer.editor.autocorrectionType = options.autocorrect ? .default : .no
            self.composer.editor.inlinePredictionType = options.predictions ? .default : .no
            self.effort.haptics = options.haptics
        }
        workspace.updateInput?()
        view.bringSubviewToFront(tabs)
        workspace.dictate = { [weak self] in self?.dictate() }
        workspace.drawer = { [weak self] in self?.left.sendActions(for: .touchUpInside) }
        workspace.profile = { [weak self] in
            guard let self else { return }
            self.present(UIHostingController(rootView: KernelProfileSettings(model: self.workspace)), animated: true)
        }
        workspace.settings = { [weak self] in self?.openSettings() }
        workspace.choose = { [weak self] in self?.openCard($0) }
        workspace.notice = { [weak self] in self?.placeholder($0) }
        workspace.refresh = { [weak self] in
            guard let self else { return }
            let accent = self.workspace.chatAccent
            if self.composer.chatAccent != accent {
                self.composer.chatAccent = accent
                self.effort.chatAccent = accent
                self.feed.rootView.accent = accent
                self.history.update(self.store)
            }
            if !self.testingLayout || self.workspace.theme != 0 {
                self.view.window?.overrideUserInterfaceStyle =
                    UIUserInterfaceStyle(rawValue: self.workspace.theme) ?? .unspecified
            }
            self.rebuildTabs()
        }
        rebuildTabs()
    }

    func rebuildTabs() {
        tabs.arrangedSubviews.forEach { $0.removeFromSuperview() }
        tabs.axis = .horizontal
        tabs.distribution = .fillEqually
        let tab = inProjectChat ? NestTab.tools : workspace.tab
        var items: [(UIImage, String, Int)] = [
            (tab == .home ? ChatIcon.home : ChatIcon.homeOutline, "首页", 0),
            (tab == .kernel ? ChatIcon.faceFilled : ChatIcon.face, workspace.name, 1),
            (tab == .tools && !workspace.sortingTools ? ChatIcon.moreFilled : ChatIcon.more, "更多", 2),
        ]
        if let pin = workspace.pinned {
            items.insert((pin.icon, pin.rawValue, 3), at: 2)
        }
        for (icon, title, index) in items {
            let slot = UIView()
            let button = symbol(icon, title, "tab" + String(index))
            button.frame = CGRect(x: 10, y: 0, width: 66, height: 40)
            button.autoresizingMask = [.flexibleLeftMargin, .flexibleRightMargin]
            slot.bounds.size = CGSize(width: 86, height: 40)
            if index == tab.rawValue && !workspace.sortingTools {
                button.accessibilityTraits.insert(.selected)
                button.backgroundColor = Nest.selected
                button.tintColor = Nest.pair(0x242224, 0xf4f4f4)
                button.layer.cornerRadius = 20
            } else {
                button.tintColor = Nest.tabIcon
            }
            button.addAction(
                UIAction { [weak self] _ in
                    guard let self else { return }
                    if self.inProjectChat {
                        guard !self.returningToProject else { return }
                        self.view.endEditing(true)
                        self.finishProjectChat()
                        self.closeProjectHub()
                    }
                    if let target = NestTab(rawValue: index) {
                        if target == .home && self.workspace.tab == .home {
                            self.store.newChat()
                        } else {
                            self.showTab(target)
                        }
                    } else if let pin = self.workspace.pinned {
                        self.openCard(pin)
                    }
                }, for: .touchUpInside)
            slot.addSubview(button)
            tabs.addArrangedSubview(slot)
        }
        updateTabVisibility()
        view.setNeedsLayout()
    }
    func updateTabVisibility() {
        // A quote or draft keeps the composer expanded after keyboard dismissal.
        // The keyboard layout guide determines when the tab strip is covered.
        let visible = workspace.modern && !workspace.keyboardUp && effort.isHidden
        tabs.alpha = visible ? (workspace.sortingTools ? 0.45 : 1) : 0
        tabs.isUserInteractionEnabled = visible && !workspace.sortingTools
        tabs.accessibilityElementsHidden = workspace.sortingTools
    }

    func showTab(_ target: NestTab) {
        guard target != workspace.tab else { return }
        if workspace.sortingTools { workspace.sortingTools = false }
        workspace.dictation?.cancel()
        view.endEditing(true)
        speech.stopSpeaking(at: .immediate)
        workspace.tab = target
        extra.view.isHidden = target == .home
        for sub in [chatCanvas, scroll, greeting.view, leftGlass, left, right, projectButton, jump, composer, effort] {
            sub?.accessibilityElementsHidden = target != .home
        }
        if target == .home {
            updateHeader()
        } else if !UIAccessibility.isReduceMotionEnabled {
            extra.view.layer.add(CATransition(), forKey: "tabFade")
        }
        rebuildTabs()
    }

    func openSettings() {
        let screen = UIHostingController(rootView: SettingsFlow(model: workspace, root: .settings))
        screen.modalPresentationStyle = .pageSheet
        present(screen, animated: true)
    }
    // Keep the hub alive while the chat is open. This preserves list scroll positions,
    // the active project, the selected filter and the folder stack in the library.
    private func showProjectList(_ visible: Bool) {
        guard let host = projectHost else { return }
        host.rootView.coveredByChat = !visible
        host.safeAreaRegions = visible ? .all : .container
        if visible {
            view.bringSubviewToFront(host.view)
        } else {
            view.insertSubview(host.view, belowSubview: chatCanvas)
        }
        host.view.accessibilityElementsHidden = !visible
        host.view.isUserInteractionEnabled = visible
        for item in [chatCanvas, left, right] {
            item.accessibilityElementsHidden = visible || workspace.tab != .home
        }
        tabs.accessibilityElementsHidden = visible
        extra.view.accessibilityElementsHidden = visible
    }

    private func closeProjectHub() {
        guard let host = projectHost else { return }
        workspace.rememberHub(nil)
        showProjectList(false)
        host.willMove(toParent: nil)
        host.view.removeFromSuperview()
        host.removeFromParent()
        projectHost = nil
    }

    private func setProjectSlide(_ distance: CGFloat) {
        guard let host = projectHost else { return }
        let width = max(1, view.bounds.width)
        let x = min(width, max(0, distance))
        chatCanvas.transform = CGAffineTransform(translationX: x, y: 0)
        chatCanvas.layer.cornerRadius = min(60, x * 2)
        host.view.transform = CGAffineTransform(translationX: (x - width) * 0.30, y: 0)
        projectShade.alpha = 0.10 * (1 - x / width)
        projectButton.alpha = max(0, min(1, 2 - x / 70))
        right.alpha = min(1, (1 - x / width) * 2)
    }

    private func enterProjectChat(_ project: String, thread: UUID?, text: String, file: ChatAttachment?) {
        guard let host = projectHost, !inProjectChat else { return }
        view.endEditing(true)
        showTab(.home)
        workspace.rememberHub(nil)
        chatReturn = chatPan.events.sink { [weak self] event in
            guard let self, !self.returningToProject else { return }
            switch event {
            case .drag(let dx): self.setProjectSlide(dx)
            case .cancel:
                UIView.animate(withDuration: 0.22, delay: 0, options: [.beginFromCurrentState, .curveEaseOut]) {
                    self.setProjectSlide(0)
                }
            case .finish: self.returnToProject()
            }
        }
        // Measure the pan in stationary coordinates, even when it starts near the right edge.
        view.addGestureRecognizer(chatPan.gesture)
        chatCanvas.layer.cornerCurve = .continuous
        chatCanvas.clipsToBounds = true
        left.setImage(UIImage(resource: .sdkChevronLeft), for: .normal)
        left.accessibilityIdentifier = "projectBack"
        left.accessibilityLabel = "返回"
        if let thread {
            store.select(thread)
        } else {
            store.newChat(project: project)
            if let file {
                store.draft(text)
                composer.reset(text)
                composer.file = file
            } else if !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                store.send(text)
            }
        }
        updateHeader()
        rebuildTabs()
        showProjectList(false)
        projectShade.frame = view.bounds
        projectShade.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        projectShade.backgroundColor = .black
        projectShade.isUserInteractionEnabled = false
        projectShade.alpha = 0
        view.insertSubview(projectShade, belowSubview: chatCanvas)
        view.layoutIfNeeded()
        if !UIAccessibility.isReduceMotionEnabled {
            chatCanvas.alpha = 0
            UIView.animate(withDuration: 0.2) { self.chatCanvas.alpha = 1 }
        }
        if store.current.messages.isEmpty { composer.focus() }
        host.rootView.updates.send()
    }

    func returnToProject() {
        guard let host = projectHost, inProjectChat, !returningToProject else { return }
        returningToProject = true
        view.endEditing(true)
        workspace.dictation?.cancel()
        host.rootView.updates.send()
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.25, delay: 0,
                       options: [.beginFromCurrentState, .curveEaseOut]) {
            self.setProjectSlide(self.view.bounds.width)
        } completion: { [weak self] _ in
            guard let self else { return }
            self.workspace.rememberHub(host.rootView.initial, project: self.store.current.projectKey)
            self.showProjectList(true)
            self.finishProjectChat()
            self.showTab(host.rootView.origin)
        }
    }

    private func finishProjectChat() {
        view.removeGestureRecognizer(chatPan.gesture)
        chatReturn = nil
        returningToProject = false
        chatCanvas.transform = .identity
        chatCanvas.layer.cornerRadius = 0
        chatCanvas.clipsToBounds = false
        projectHost?.view.transform = .identity
        projectShade.removeFromSuperview()
        right.alpha = 1
        projectButton.alpha = 1
        left.setImage(ChatIcon.menu, for: .normal)
        left.accessibilityIdentifier = "drawer"
        left.accessibilityLabel = "历史会话"
        updateHeader()
        rebuildTabs()
    }

    func openCard(_ card: ToolCard, initialProject:String? = nil) {
        if card == .usage {
            view.endEditing(true)
            let sheet = UIHostingController(rootView: UsageScreen(model: workspace))
            sheet.modalPresentationStyle = .pageSheet
            present(sheet, animated: true)
            return
        }
        let testingProjects = testingLayout && ["projects","projectUI"].contains(ProcessInfo.processInfo.environment["NEST_FIXTURE"] ?? "")
        if (workspace.preferences.cloud != nil || testingProjects) && [.projects,.library,.images].contains(card) {
            guard projectHost == nil else { return }
            workspace.rememberHub(card, project: initialProject)
            let hub = ProjectHub(origin: workspace.tab, accent: workspace.chatAccent, prefs: workspace.preferences, chats: store, open: {
                [weak self] thread, project, text, file in
                guard let self else { return }
                if let project {
                    self.enterProjectChat(project, thread: thread, text: text, file: file)
                } else {
                    self.closeProjectHub()
                    self.showTab(.home)
                    self.store.newChat()
                    self.composer.file = file
                    self.composer.focus()
                }
            }, initial: card, initialProject: initialProject, sessionFile: workspace.sessionURL, changedProject: { [weak self] project in
                guard let self, !self.inProjectChat else { return }
                self.workspace.rememberHub(card, project: project)
            }, close: { [weak self] in
                self?.closeProjectHub()
            }, navigate: { [weak self] tab in
                self?.closeProjectHub()
                self?.showTab(tab)
            })
            view.endEditing(true)
            let host = UIHostingController(rootView: hub)
            projectHost = host
            addChild(host)
            host.view.backgroundColor = .clear
            host.view.addGestureRecognizer(hub.pan.gesture)
            host.view.frame = view.bounds
            host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(host.view)
            host.didMove(toParent: self)
            showProjectList(true)
        } else if card == .customize || card == .plugins {
            let routing = SettingsFlow(model: workspace, root: card == .customize ? .customize : .plugins)
            present(UIHostingController(rootView: routing), animated: true)
        } else if card == .images {
            let preview = UIAlertController(title: "图像", message: "在新聊天中预览生成动效和图片加载界面。仅在本机演示，不会请求生图。", preferredStyle: .alert)
            preview.addAction(UIAlertAction(title: "取消", style: .cancel))
            let start = UIAlertAction(title: "预览动效", style: .default) { [weak self] _ in
                guard let self, !self.store.active else { return }
                self.showTab(.home)
                self.store.newChat()
                self.store.send(ImageDemo.prompt, imageDemo: true)
            }
            start.isEnabled = !store.active
            preview.addAction(start)
            present(preview, animated: true)
        } else {
            present(UIHostingController(rootView: ToolDetail(model: workspace, card: card)), animated: true)
        }
    }
}
