import SwiftUI

enum ToolCard: String, CaseIterable, Identifiable {
    case codex = "Codex", projects = "项目", library = "资料空间", images = "图像", tasks = "定时任务"
    case plugins = "插件", customize = "自定义", finances = "财务", sites = "站点"
    var id: String { rawValue }
}

enum NestTab: Int { case home, kernel, tools }

@MainActor
final class Workspace: ObservableObject {
    @Published var tab = NestTab.home
    @Published var order: [ToolCard] { didSet { defaults?.set(order.map(\.rawValue), forKey: "cardOrder") } }
    @Published var pinned: ToolCard? { didSet { defaults?.set(pinned?.rawValue, forKey: "pinnedCard"); refresh?() } }
    @Published var name: String { didSet { defaults?.set(name, forKey: "assistantName"); refresh?() } }
    @Published var modern: Bool { didSet { defaults?.set(modern, forKey: "modern"); refresh?() } }
    @Published var theme: Int { didSet { defaults?.set(theme, forKey: "theme"); refresh?() } }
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
    let preferences: PreferenceStore
    var profile: (() -> Void)?
    var refresh: (() -> Void)?
    var drawer: (() -> Void)?
    var settings: (() -> Void)?
    var choose: ((ToolCard) -> Void)?
    var notice: ((String) -> Void)?
    private let defaults: UserDefaults?

    init(defaults: UserDefaults? = .standard) {
        self.defaults = defaults
        preferences = PreferenceStore(defaults: defaults)
        let saved = defaults?.stringArray(forKey: "cardOrder")?.compactMap(ToolCard.init(rawValue:)) ?? []
        var seen = Set<ToolCard>()
        order = (saved + ToolCard.allCases).filter { seen.insert($0).inserted }
        pinned = defaults?.string(forKey: "pinnedCard").flatMap(ToolCard.init(rawValue:))
        name = defaults?.string(forKey: "assistantName") ?? "Kernel"
        modern = defaults?.object(forKey: "modern") as? Bool ?? true
        animated = defaults?.object(forKey: "animate") as? Bool ?? true
        theme = defaults?.integer(forKey: "theme") ?? 0
    }

    var matches: [ToolCard] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return order.filter { term.isEmpty || $0.rawValue.localizedCaseInsensitiveContains(term) }
    }

    func send() {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (!text.isEmpty || pending != nil), !thinking else { return }
        let message = Message(.user, text)
        let attached = pending != nil
        sentAttachments[message.id] = pending
        pending = nil
        messages.append(message)
        draft = ""
        thinking = true
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(850))
            guard let self else { return }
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
        view.bringSubviewToFront(tabs)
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
        let tab = workspace.tab
        var items: [(UIImage, String, Int)] = [
            (tab == .home ? ChatIcon.home : ChatIcon.homeOutline, "首页", 0),
            (tab == .kernel ? ChatIcon.faceFilled : ChatIcon.face, workspace.name, 1),
            (tab == .tools ? ChatIcon.moreFilled : ChatIcon.more, "更多", 2),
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
            if index == tab.rawValue {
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
        let visible = workspace.modern && (workspace.tab == .home ? !composer.expanded : !workspace.keyboardUp)
        tabs.alpha = visible ? 1 : 0
        tabs.isUserInteractionEnabled = visible
    }

    func showTab(_ target: NestTab) {
        guard target != workspace.tab else { return }
        view.endEditing(true)
        speech.stopSpeaking(at: .immediate)
        workspace.tab = target
        extra.view.isHidden = target == .home
        for sub in [scroll, greeting.view, leftGlass, left, right, jump, composer, effort] {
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
    func openCard(_ card: ToolCard) {
        if card == .customize || card == .plugins {
            let routing = SettingsFlow(model: workspace, root: card == .customize ? .customize : .plugins)
            present(UIHostingController(rootView: routing), animated: true)
        } else {
            present(UIHostingController(rootView: ToolDetail(model: workspace, card: card)), animated: true)
        }
    }
}
