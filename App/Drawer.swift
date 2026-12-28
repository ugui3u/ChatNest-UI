import SwiftUI
import UIKit

enum DrawerAction {
    case navigate(NestTab), settings, search(Bool)
    case select(UUID), pin(UUID), create, close, placeholder(String)
    case shareProfile(String), details(String, String), rename(UUID, String), archive(UUID), delete(UUID)
}

struct HistoryPanel: View {
    var assistantName = "Kernel"
    var rows: [ThreadRecord] = []
    var selected: UUID?
    var available = CGSize(width: 402, height: 874)
    var action: (DrawerAction) -> Void = { _ in }
    @State private var archived = false
    private var shown: [ThreadRecord] {
        rows.filter {
            $0.archived == archived && (!$0.messages.isEmpty || !$0.draft.isEmpty)
        }
    }
    private func primary(_ target: NestTab, _ name: String, _ icon: UIImage, opticalX: CGFloat = 0) -> some View {
        Button {
            action(.navigate(target))
        } label: {
            HStack(spacing: 17) {
                Image(uiImage: icon).renderingMode(.template).frame(width: 28).offset(x: opticalX, y: 0.33)
                Text(name)
            }.font(.system(size: 22, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading).contentShape(Rectangle())
        }.accessibilityIdentifier("navigate" + String(target.rawValue))
    }
    @ViewBuilder private func group(_ pinned: Bool) -> some View {
        let items = shown.filter { $0.pinned == pinned }
        if !items.isEmpty {
            Text(pinned ? "置顶" : "聊天").font(.system(size: 17, weight: .semibold))
                .padding(.top, 32).frame(height: 80)
            ForEach(items) { item in
                Button {
                    action(.select(item.id))
                } label: {
                    HStack(spacing: 8) {
                        if item.assistantSummary != nil {
                            Circle().fill(
                                RadialGradient(
                                    colors: [.gray, .black], center: .topLeading, startRadius: 1, endRadius: 20)
                            )
                            .overlay(Circle().strokeBorder(.primary.opacity(0.18)))
                            .frame(width: 20, height: 20)
                        } else if pinned {
                            Image(uiImage: ChatIcon.pin).renderingMode(.template)
                        }
                        Text(item.title).lineLimit(1)
                    }
                }
                .buttonStyle(HistoryPress())
                .accessibilityIdentifier("thread-" + item.title)
                .accessibilityAddTraits(item.id == selected ? .isSelected : [])
                .contextMenu {
                    if let summary = item.assistantSummary {
                        menuButton("分享", ChatIcon.menuShare) {
                            action(.shareProfile(item.title + "\n" + summary))
                        }
                        menuButton("查看详细信息", ChatIcon.info) { action(.details(item.title, summary)) }
                        pinButton(item)
                    } else {
                        Section {
                            pinButton(item)
                            menuButton("重命名", ChatIcon.rename) { action(.rename(item.id, item.title)) }
                            menuButton("锁定聊天", ChatIcon.lock) { action(.placeholder("锁定聊天")) }
                            menuButton(
                                item.archived ? "取消归档" : "归档", item.archived ? ChatIcon.unarchive : ChatIcon.archive
                            ) {
                                action(.archive(item.id))
                            }
                            menuButton("删除", ChatIcon.trash, role: .destructive) { action(.delete(item.id)) }
                        } header: {
                            Text(item.updatedAt.formatted(.dateTime.month().day().locale(Locale(identifier: "zh_CN"))))
                        }
                    }
                } preview: {
                    HistoryPreview(item: item, available: available)
                }
                .padding(.horizontal, -28)
            }
        }
    }
    private func menuButton(_ title: String, _ icon: UIImage, role: ButtonRole? = nil, perform: @escaping () -> Void)
        -> some View
    {
        Button(role: role, action: perform) {
            Label {
                Text(title)
            } icon: {
                Image(uiImage: icon).renderingMode(.template)
            }
        }
    }
    private func pinButton(_ item: ThreadRecord) -> some View {
        menuButton(item.pinned ? "取消置顶" : "置顶", item.pinned ? ChatIcon.unpin : ChatIcon.pin) {
            action(.pin(item.id))
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    primary(.home, "首页", ChatIcon.homeOutline, opticalX: -0.33)
                    primary(.kernel, assistantName, ChatIcon.faceLarge)
                    primary(.tools, "更多", ChatIcon.moreLarge)
                    if archived || rows.contains(where: { $0.archived }) {
                        Button(archived ? "返回聊天" : "已归档") { archived.toggle() }
                            .frame(height: 44)
                    }
                    group(true)
                    group(false)
                }.padding(.horizontal, 28).padding(.top, 24).padding(.bottom, 95)
            }.scrollDismissesKeyboard(.interactively)
                .mask {
                    VStack(spacing: 0) {
                        Color.black
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: 42)
                        Color.clear.frame(height: 52)
                    }
                    .ignoresSafeArea(edges: .top)
                }
            HStack {
                Button {
                    action(.create)
                } label: {
                    HStack(spacing: 8) {
                        Image(uiImage: ChatIcon.compose).renderingMode(.template)
                        Text("新建")
                    }.font(.system(size: 17, weight: .semibold))
                        .frame(width: 102, height: 48).background(Color(uiColor: Nest.accent), in: Capsule())
                        .foregroundStyle(.white)
                }.accessibilityIdentifier("newChat")
                Spacer()
                HStack(spacing: 6) {
                    Button {
                        action(.search(archived))
                    } label: {
                        Image(uiImage: ChatIcon.search).renderingMode(.template).frame(width: 52, height: 48)
                            .accessibilityLabel("搜索聊天")
                    }
                    Button {
                        action(.settings)
                    } label: {
                        Image(uiImage: ChatIcon.settings).renderingMode(.template).offset(y: 0.33).frame(
                            width: 52, height: 48
                        )
                        .accessibilityLabel("设置")
                    }
                }
                .background(Color(uiColor: Nest.bar).opacity(0.92), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.5), lineWidth: 1).allowsHitTesting(false))
            }.shadow(color: .black.opacity(0.16), radius: 17, y: 4)
                .padding(.leading, 38).padding(.trailing, 2).padding(.bottom, 4)
        }
        .buttonStyle(.plain)
        .font(.system(size: 17))
        .foregroundStyle(Color(uiColor: Nest.ink))
    }
}

final class Drawer: UIViewController, UIGestureRecognizerDelegate {
    var onEdgeOpen: (() -> Void)?
    var action: ((DrawerAction) -> Void)?
    private let panel = UIHostingController(rootView: HistoryPanel())
    private let scrim = UIControl()
    private let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
    private let shade = CAGradientLayer()
    private var origin: CGFloat = 0
    private var progress: CGFloat = 0
    private(set) var open = false
    private var animation: UIViewPropertyAnimator?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.addSubview(blur)
        blur.layer.addSublayer(shade)
        shade.startPoint = CGPoint(x: 0, y: 0.5)
        shade.endPoint = CGPoint(x: 1, y: 0.5)
        shade.colors = [UIColor.black.withAlphaComponent(0.09).cgColor, UIColor.clear.cgColor]
        view.addSubview(scrim)
        scrim.addAction(UIAction { [weak self] _ in self?.show(false) }, for: .touchUpInside)
        addChild(panel)
        view.addSubview(panel.view)
        panel.view.backgroundColor = .clear
        panel.didMove(toParent: self)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(drag(_:)))
        pan.delegate = self
        view.addGestureRecognizer(pan)
        view.isHidden = true
    }
    func installEdge(on target: UIView, scroll: UIScrollView) {
        let edge = UIScreenEdgePanGestureRecognizer(target: self, action: #selector(drag(_:)))
        edge.edges = .left
        edge.delegate = self
        target.addGestureRecognizer(edge)
        scroll.panGestureRecognizer.require(toFail: edge)
    }
    func update(_ store: ChatStore) {
        panel.rootView = HistoryPanel(
            assistantName: (parent as? ChatController)?.workspace.name ?? "Kernel", rows: store.items,
            selected: store.selected, available: view.bounds.size
        ) {
            [weak self] event in
            self?.action?(event)
        }
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        blur.frame = view.bounds
        shade.frame = blur.bounds
        scrim.frame = view.bounds
        // The right gutter belongs to the scrim. All list hit-testing stays above it.
        panel.view.bounds = CGRect(x: 0, y: 0, width: view.bounds.width - 36, height: view.bounds.height)
        panel.view.center = CGPoint(x: (view.bounds.width - 36) / 2, y: view.bounds.midY)
    }
    private func apply(_ p: CGFloat) {
        progress = p
        blur.alpha = min(1, p * 1.6)
        panel.view.alpha = p
        panel.view.transform = CGAffineTransform(translationX: -(1 - p) * view.bounds.width * 0.68, y: 0)
    }
    private func interrupt() {
        if let animation, animation.isRunning {
            let opacity = panel.view.layer.presentation()?.opacity ?? Float(progress)
            animation.stopAnimation(true)
            apply(CGFloat(opacity))
        }
        animation = nil
    }
    func show(_ visible: Bool) {
        interrupt()
        if view.isHidden { apply(0) }
        if visible { parent?.view.endEditing(true) } else { view.endEditing(true) }
        view.isHidden = false
        open = visible
        view.accessibilityViewIsModal = visible
        let animator = UIViewPropertyAnimator(
            duration: UIAccessibility.isReduceMotionEnabled ? 0.1 : Nest.motion,
            dampingRatio: 0.84
        ) { [weak self] in self?.apply(visible ? 1 : 0) }
        animator.addCompletion { [weak self] _ in
            self?.view.isHidden = !visible
            self?.animation = nil
        }
        animation = animator
        animator.startAnimation()
    }
    @objc private func drag(_ pan: UIPanGestureRecognizer) {
        switch pan.state {
        case .began:
            interrupt()
            origin = progress
            parent?.view.endEditing(true)
            if !open { onEdgeOpen?() }
            apply(origin)
            view.isHidden = false
        case .changed:
            let delta = pan.translation(in: view).x / max(1, view.bounds.width * 0.68)
            apply(min(1, max(0, origin + delta)))
        case .ended, .cancelled, .failed:
            show(
                DrawerGesture.settle(
                    progress: progress, velocity: pan.velocity(in: view).x,
                    wasOpen: open, cancelled: pan.state != .ended))
        default: break
        }
    }
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer is UIScreenEdgePanGestureRecognizer { return !open }
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let v = pan.velocity(in: view)
        return open && v.x < 0 && abs(v.x) > abs(v.y)
    }
}
