import SwiftUI
import UIKit
import CoreImage

enum DrawerAction {
    case navigate(NestTab), settings, search(Bool)
    case select(UUID), pin(UUID), create, close, placeholder(String)
    case shareProfile(String), details(String, String), rename(UUID, String), archive(UUID), delete(UUID)
}

// Move only the list. The footer fades in at its resting location.
private final class DrawerMotion: ObservableObject {
    @Published var offset: CGFloat = 0
}

private struct ListShift: ViewModifier {
    @ObservedObject var motion: DrawerMotion
    func body(content: Content) -> some View { content.offset(x: motion.offset) }
}

private struct HistoryTopEdge: ViewModifier {
    nonisolated static let space = "historyViewport"

    func body(content: Content) -> some View {
        // The viewport starts at the safe area. Soften only the moving rows
        // as they cross it, leaving the glass backdrop and footer untouched.
        content.visualEffect { effect, geometry in
            let y = geometry.frame(in: .named(Self.space)).midY
            let amount = min(1, max(0, (16 - y) / 70))
            return effect.blur(radius: 2.4 * amount).opacity(1 - 0.12 * amount)
        }
    }
}

private struct HistoryPanel: View {
    let motion: DrawerMotion
    @Environment(\.colorScheme) private var scheme
    var assistantName = "Kernel"
    var accent: ChatAccent = .black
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
            .modifier(HistoryTopEdge())
    }
    @ViewBuilder private func group(_ pinned: Bool) -> some View {
        let items = shown.filter { $0.pinned == pinned }
        if !items.isEmpty {
            Text(pinned ? "置顶" : "聊天").font(.system(size: 17, weight: .semibold))
                .modifier(HistoryTopEdge())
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
                    HistoryPreview(item: item, available: available, accent: accent)
                }
                .padding(.horizontal, -28)
                .modifier(HistoryTopEdge())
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
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    primary(.home, "首页", ChatIcon.homeOutline, opticalX: -0.33)
                    primary(.kernel, assistantName, ChatIcon.faceLarge)
                    primary(.tools, "更多", ChatIcon.moreLarge)
                    if archived || rows.contains(where: { $0.archived }) {
                        Button(archived ? "返回聊天" : "已归档") { archived.toggle() }
                            .frame(height: 44)
                            .modifier(HistoryTopEdge())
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
                .modifier(ListShift(motion: motion))
            HStack {
                Button {
                    action(.create)
                } label: {
                    HStack(spacing: 8) {
                        Image(uiImage: ChatIcon.compose).renderingMode(.template)
                        Text("新建")
                    }.font(.system(size: 17, weight: .semibold))
                        .frame(width: 102, height: 48).background(Color(uiColor: accent.create), in: Capsule())
                        .overlay(Capsule().strokeBorder(.white.opacity(scheme == .dark ? 0.35 : 0), lineWidth: 0.75))
                        .foregroundStyle(Color(uiColor: accent.buttonInk))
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
                .overlay(Capsule().strokeBorder(.white.opacity(scheme == .dark ? 0.12 : 0.5), lineWidth: 0.8).allowsHitTesting(false))
            }.shadow(color: .black.opacity(0.16), radius: 17, y: 4)
                .padding(.leading, 38).padding(.trailing, 2).padding(.bottom, 4)
        }
        .coordinateSpace(name: HistoryTopEdge.space)
        .buttonStyle(.plain)
        .font(.system(size: 17))
        .foregroundStyle(Color(uiColor: Nest.ink))
    }
}

private final class BlurMask: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    override init(frame: CGRect) {
        super.init(frame: frame)
        let gradient = layer as! CAGradientLayer
        gradient.startPoint = CGPoint(x: 0, y: 0.5)
        gradient.endPoint = CGPoint(x: 1, y: 0.5)
        gradient.colors = [UIColor.black.cgColor, UIColor.black.cgColor, UIColor.clear.cgColor]
        gradient.locations = [0, 0.18, 1]
    }
    required init?(coder: NSCoder) { fatalError() }
}

final class Drawer: UIViewController, UIGestureRecognizerDelegate {
    var onSwipeOpen: (() -> Void)?
    var action: ((DrawerAction) -> Void)?
    private let motion = DrawerMotion()
    private lazy var panel = UIHostingController(rootView: HistoryPanel(motion: motion))
    private let scrim = UIControl()
    private let blur = UIVisualEffectView()
    private let leftBlur = UIVisualEffectView()
    private let nightBackdrop = UIImageView()
    private static let renderContext = CIContext(options: [.workingColorSpace: NSNull(), .cacheIntermediates: false])
    private let shade = CAGradientLayer()
    private var frost: UIViewPropertyAnimator?
    private var removingBlur = false
    private let openingPan = UIPanGestureRecognizer()
    private var travel: CGFloat = 1
    private var origin: CGFloat = 0
    private var progress: CGFloat = 0
    private(set) var open = false
    private var displayLink: CADisplayLink?
    private var startTime: CFTimeInterval = 0
    private var duration: CFTimeInterval = 0
    private var startProgress: CGFloat = 0

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.addSubview(blur)
        view.addSubview(leftBlur)
        view.addSubview(nightBackdrop)
        view.layer.addSublayer(shade)
        shade.startPoint = CGPoint(x: 0, y: 0.5)
        shade.endPoint = CGPoint(x: 1, y: 0.5)
        updateTint()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Drawer, _) in self.updateTint() }
        view.addSubview(scrim)
        scrim.addAction(UIAction { [weak self] _ in self?.show(false) }, for: .touchUpInside)
        addChild(panel)
        view.addSubview(panel.view)
        panel.view.backgroundColor = .clear
        panel.didMove(toParent: self)
        let pan = UIPanGestureRecognizer(target: self, action: #selector(drag(_:)))
        pan.maximumNumberOfTouches = 1
        pan.delegate = self
        view.addGestureRecognizer(pan)
        view.isHidden = true
    }

    private func updateTint() {
        let dark = traitCollection.userInterfaceStyle == .dark
        if dark {
            shade.locations = [0, 0.22, 0.42, 0.63, 1]
            shade.colors = [27, 21, 9, 0, 0].map {
                UIColor(white: 1, alpha: CGFloat($0) / 255).cgColor
            }
            return
        }
        nightBackdrop.image = nil
        shade.locations = [0, 0.23, 0.54, 0.55, 0.79, 1]
        let edge = UIColor.black
        let canvas = Nest.canvas.resolvedColor(with: traitCollection)
        shade.colors = [edge.withAlphaComponent(0.065).cgColor, edge.withAlphaComponent(0.045).cgColor,
                        edge.withAlphaComponent(0).cgColor, canvas.withAlphaComponent(0).cgColor,
                        canvas.withAlphaComponent(0.38).cgColor, canvas.withAlphaComponent(0.50).cgColor]
    }

    func installSwipe(on target: UIView, scroll: UIScrollView) {
        openingPan.addTarget(self, action: #selector(drag(_:)))
        openingPan.maximumNumberOfTouches = 1
        openingPan.delegate = self
        target.addGestureRecognizer(openingPan)
        scroll.panGestureRecognizer.require(toFail: openingPan)
    }

    func update(_ store: ChatStore) {
        let workspace = (parent as? ChatController)?.workspace
        panel.rootView = HistoryPanel(
            motion: motion, assistantName: workspace?.name ?? "Kernel", accent: workspace?.chatAccent ?? .black, rows: store.items,
            selected: store.selected, available: view.bounds.size
        ) {
            [weak self] event in
            self?.action?(event)
        }
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        blur.frame = view.bounds
        if leftBlur.frame != view.bounds {
            leftBlur.frame = view.bounds
            leftBlur.mask = BlurMask(frame: leftBlur.bounds)
        }
        nightBackdrop.frame = blur.bounds
        shade.frame = blur.bounds
        scrim.frame = view.bounds
        // The right gutter belongs to the scrim. All list hit-testing stays above it.
        panel.view.bounds = CGRect(x: 0, y: 0, width: view.bounds.width - 36, height: view.bounds.height)
        panel.view.center = CGPoint(x: (view.bounds.width - 36) / 2, y: view.bounds.midY)
    }
    // System materials lift the black level. Keep the bubbles visible through
    // a low-resolution, blurred copy. Only the filtered image lives until dismissal.
    private func prepareNightBackdrop() {
        guard traitCollection.userInterfaceStyle == .dark, let host = parent?.view,
              !UIAccessibility.isReduceTransparencyEnabled, !host.bounds.isEmpty else { return }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 0.5
        format.opaque = true
        let frame = UIGraphicsImageRenderer(size: host.bounds.size, format: format).image { _ in
            host.drawHierarchy(in: host.bounds, afterScreenUpdates: false)
        }
        guard let original = frame.cgImage else { return }
        let input = CIImage(cgImage: original)
        let softened = input.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 10])
            .cropped(to: input.extent)
            .applyingFilter("CIColorControls", parameters: [
                kCIInputSaturationKey: 2.8, kCIInputContrastKey: 0.30, kCIInputBrightnessKey: -0.35
            ])
        if let output = Self.renderContext.createCGImage(softened, from: input.extent) {
            nightBackdrop.image = UIImage(cgImage: output)
        }
    }

    private func prepare() {
        if frost != nil { return }
        if view.isHidden { prepareNightBackdrop() }
        removingBlur = progress == 1
        view.isHidden = false
        view.layoutIfNeeded()
        let effect = removingBlur ? nil : UIBlurEffect(style: .systemUltraThinMaterial)
        // Scrub blur radius, not the opacity of a fully blurred image.
        let animator = UIViewPropertyAnimator(duration: 1, curve: .linear) { [weak self] in
            self?.blur.effect = effect
            self?.leftBlur.effect = effect
        }
        animator.pausesOnCompletion = true
        animator.pauseAnimation()
        frost = animator
        apply(progress)
    }

    private func apply(_ p: CGFloat) {
        progress = min(1, max(0, p))
        let reveal = DrawerGesture.reveal(progress)
        frost?.fractionComplete = removingBlur ? 1 - progress : progress
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        nightBackdrop.alpha = progress * progress
        shade.opacity = Float(progress)
        CATransaction.commit()
        panel.view.alpha = reveal
        motion.offset = UIAccessibility.isReduceMotionEnabled ? 0 : -(1 - progress) * view.bounds.width * 0.32
    }

    private func interrupt() {
        displayLink?.invalidate()
        displayLink = nil
    }

    func show(_ visible: Bool) {
        interrupt()
        if visible { parent?.view.endEditing(true) } else { view.endEditing(true) }
        prepare()
        open = visible
        view.accessibilityViewIsModal = visible
        startProgress = progress
        let remaining = abs((visible ? 1 : 0) - progress)
        if remaining < 0.001 { finish(); return }
        duration = UIAccessibility.isReduceMotionEnabled ? 0.1 : Nest.motion * Double(sqrt(remaining))
        startTime = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(step(_:)))
        displayLink = link
        link.add(to: .main, forMode: .common)
    }

    @objc private func step(_ link: CADisplayLink) {
        let t = min(1, (link.targetTimestamp - startTime) / duration)
        if t >= 1 { finish(); return }
        let eased = 1 - pow(1 - t, 3)
        apply(startProgress + ((open ? 1 : 0) - startProgress) * eased)
    }

    private func finish() {
        interrupt()
        apply(open ? 1 : 0)
        // Leave a real material at rest. A paused animator would keep the UI busy.
        frost?.stopAnimation(false)
        frost?.finishAnimation(at: open == removingBlur ? .start : .end)
        frost = nil
        view.isHidden = !open
        if !open { nightBackdrop.image = nil }
    }

    @objc private func drag(_ pan: UIPanGestureRecognizer) {
        guard let host = parent?.view else { return }
        let dx = pan.translation(in: host).x
        switch pan.state {
        case .began:
            interrupt()
            origin = progress
            let start = pan.location(in: host).x - dx
            travel = DrawerGesture.travel(width: host.bounds.width, start: start, opening: !open)
            host.endEditing(true)
            if !open { onSwipeOpen?() }
            prepare()
            apply(origin + dx / travel)
        case .changed:
            apply(origin + dx / travel)
        case .ended, .cancelled, .failed:
            show(DrawerGesture.settle(progress: progress, velocity: pan.velocity(in: host).x,
                                      wasOpen: open, cancelled: pan.state != .ended))
        default: break
        }
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard recognizer === openingPan else { return true }
        guard !open, let host = parent as? ChatController, host.effort.isHidden, !host.workspace.sortingTools,
              host.projectHost == nil, host.presentedViewController == nil else { return false }
        var node = touch.view
        while let element = node, element !== host.view {
            if element is UISlider || element is UITextField { return false }
            if let text = element as? UITextView, text.isEditable || text.selectedRange.length > 0 { return false }
            if let scroll = element as? UIScrollView, scroll.isScrollEnabled,
               scroll.contentSize.width > scroll.bounds.width + 1 { return false }
            node = element.superview
        }
        return true
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer else { return true }
        let v = pan.velocity(in: pan.view)
        guard abs(v.x) > abs(v.y) * 1.2 else { return false }
        return pan === openingPan ? !open && v.x > 0 : open && v.x < 0
    }

    func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        guard let scroll = other.view as? UIScrollView else { return false }
        return other === scroll.panGestureRecognizer && scroll.contentSize.width <= scroll.bounds.width + 1
    }
}
