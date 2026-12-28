import UIKit
import SwiftUI
import AVFoundation

final class ChatController: UIViewController, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    let store: ChatStore
    let composer = Composer()
    let history = Drawer()
    var recentSearches: [UUID] = []
    private var followUpDelay: Task<Void, Never>?
    let effort = EffortPanel()
    let speech = AVSpeechSynthesizer()
    let scroll = UIScrollView()
    let feed = UIHostingController(rootView: Transcript())
    let greeting = UIHostingController(rootView: Greeting())
    let topFade = Fade(top: true)
    let bottomFade = Fade(top: false)
    let leftGlass = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
    let left = symbol(ChatIcon.menu, "历史会话", "drawer")
    let right = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
    let voice = symbol(NavigationInk.voice, "语音", "voice")
    let more = symbol(ChatIcon.ellipsis, "更多", "more")
    let jump = symbol(ChatIcon.jump, "回到底部", "jump")
    let tabs = UIStackView()
    var barHeight: NSLayoutConstraint!
    private var barSide: NSLayoutConstraint!
    private var following = true
    private var previousWidth: CGFloat = 0
    private var lastBottom: CGFloat = -1
    private var anchor: CGFloat?
    private var settingOffset = false
    private var currentID: UUID?
    private var measuredHeight: CGFloat = 0
    let testingLayout = ProcessInfo.processInfo.arguments.contains("-ui-test")
    private var lastExpanded = false

    lazy var workspace = Workspace(defaults: testingLayout ? nil : .standard)
    lazy var extra = UIHostingController(rootView: ExtraScreen(model: workspace))

    init(store: ChatStore) {
        self.store = store
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Nest.canvas
        scroll.alwaysBounceVertical = true
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.automaticallyAdjustsScrollIndicatorInsets = false
        scroll.keyboardDismissMode = .interactive
        scroll.delegate = self
        scroll.accessibilityIdentifier = "conversation"
        view.addSubview(scroll)
        embed(feed, in: scroll)
        feed.safeAreaRegions = []
        embed(greeting, in: view)
        greeting.safeAreaRegions = []
        [topFade, bottomFade, tabs, leftGlass, left, right, jump, composer, effort].forEach { view.addSubview($0) }
        installBar()
        installControls()
        embed(extra, in: view)
        configureWorkspace()
        embed(history, in: view)
        history.installEdge(on: view, scroll: scroll)
        let tap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        scroll.addGestureRecognizer(tap)
        store.changed = { [weak self] in self?.render() }
        render()
    }
    private func embed(_ child: UIViewController, in container: UIView) {
        addChild(child)
        child.view.backgroundColor = .clear
        container.addSubview(child.view)
        child.didMove(toParent: self)
    }
    private func installBar() {
        let guide = view.keyboardLayoutGuide
        guide.usesBottomSafeArea = false
        composer.translatesAutoresizingMaskIntoConstraints = false
        barHeight = composer.heightAnchor.constraint(equalToConstant: Nest.compact)
        barSide = composer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Nest.margin)
        let follow = composer.bottomAnchor.constraint(equalTo: guide.topAnchor, constant: -Nest.keyboardGap)
        follow.priority = .defaultHigh
        // Start lifting on the first interactive frame, even before the keyboard reaches the tab strip.
        let lift = UILayoutGuide()
        view.addLayoutGuide(lift)
        NSLayoutConstraint.activate([
            barHeight, barSide, composer.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            lift.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            lift.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            lift.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -Nest.restingGap),
            lift.heightAnchor.constraint(equalTo: guide.heightAnchor, multiplier: 0.72),
            composer.bottomAnchor.constraint(lessThanOrEqualTo: view.bottomAnchor, constant: -Nest.restingGap - 18),
            composer.bottomAnchor.constraint(lessThanOrEqualTo: lift.topAnchor),
            composer.bottomAnchor.constraint(lessThanOrEqualTo: guide.topAnchor, constant: -Nest.keyboardGap), follow,
        ])
        effort.translatesAutoresizingMaskIntoConstraints = false
        effort.isHidden = true
        NSLayoutConstraint.activate([
            effort.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            effort.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            effort.topAnchor.constraint(equalTo: view.topAnchor),
            effort.bottomAnchor.constraint(equalTo: guide.topAnchor),
        ])
        composer.heightChanged = { [weak self] h, animated in
            guard let self else { return }
            self.barHeight.constant = h
            self.barSide.constant = self.composer.expanded ? 12 : Nest.margin
            self.updateHeader()
            if animated && self.view.window != nil {
                UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
                    self.view.layoutIfNeeded()
                }
            } else {
                self.view.setNeedsLayout()
            }
        }
        composer.onFocus = { [weak self] in self?.updateHeader() }
        composer.onEdit = { [weak self] value in self?.store.draft(value) }
        composer.onCancelQuote = { [weak self] in self?.store.quote(nil) }
        composer.onSend = { [weak self] input in
            guard let self else { return }
            if self.store.active { self.store.stop(); return }
            guard !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            self.following = true
            self.anchor = self.measuredHeight > 0 ? self.measuredHeight + 24 : 0
            self.composer.reset("")
            self.store.send(input)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.bounds.width, h = view.bounds.height
        let safe = view.safeAreaInsets
        scroll.frame = view.bounds
        history.view.frame = view.bounds
        topFade.frame = CGRect(x: 0, y: 0, width: w, height: safe.top + 90)
        if testingLayout {
            // XCUITest's keyboard frame can exclude the Chinese candidate strip.
            let keyboardTop = view.keyboardLayoutGuide.layoutFrame.minY
            composer.attachment.accessibilityValue = String(Double(keyboardTop))
        }
        let top = composer.frame.minY
        bottomFade.frame = CGRect(x: 0, y: top - 42, width: w, height: h - top + 42)
        let tabWidth = min(w - 8, CGFloat(tabs.arrangedSubviews.count) * 86)
        tabs.frame = CGRect(x: (w - tabWidth) / 2, y: h - max(18, safe.bottom) - 32, width: tabWidth, height: 40)
        let keyboardY = view.keyboardLayoutGuide.layoutFrame.minY
        let keyboardUp = keyboardY < h - safe.bottom - 30
        if workspace.insets != safe { workspace.insets = safe }
        if workspace.keyboardUp != keyboardUp { workspace.keyboardUp = keyboardUp; updateTabVisibility() }
        extra.view.frame = CGRect(x: 0, y: 0, width: w, height: keyboardUp ? keyboardY : h)
        left.frame = CGRect(x: 16, y: safe.top, width: 44, height: 44)
        leftGlass.frame = left.frame
        let temporaryChat = store.current.messages.isEmpty
        let size: CGFloat = more.isHidden ? 44 : (temporaryChat ? 100 : 104)
        right.frame = CGRect(x: w - 16 - size, y: safe.top, width: size, height: 44)
        voice.frame = CGRect(x: more.isHidden ? 0 : 1.67, y: 0, width: 44, height: 44)
        // The two SVGs have different optical centers inside the same control.
        more.frame = CGRect(x: temporaryChat ? 55 : 56.67, y: temporaryChat ? 0 : 0.5, width: 44, height: 44)
        jump.frame = CGRect(x: w / 2 - 18, y: top - 49.67, width: 36, height: 36)
        let focused = composer.expanded
        let titleY = focused ? top * 0.60 : top * 0.48
        greeting.view.frame = CGRect(x: 0, y: titleY - (focused ? 41 : 60), width: w, height: focused ? 110 : 220)
        if previousWidth != w {
            previousWidth = w
            render()
        } else if lastBottom != top {
            adjustScroll()
        }
    }

    func updateHeader() {
        let empty = store.current.messages.isEmpty
        let expanded = composer.expanded
        more.isHidden = empty && !expanded
        more.setImage(empty ? ChatIcon.incognito : ChatIcon.ellipsis, for: .normal)
        more.accessibilityLabel = empty ? "临时聊天" : "更多"
        more.showsMenuAsPrimaryAction = !empty
        updateTabVisibility()
        greeting.view.isHidden = !empty
        // Let the scroll view track keyboard dismissal through the focused greeting.
        greeting.view.isUserInteractionEnabled = !expanded
        if empty {
            greeting.rootView = Greeting(focused: expanded) { [weak self] in
                self?.composer.onSend?("今晚能看到哪些星星？")
            }
        }
        if lastExpanded != expanded {
            lastExpanded = expanded
            view.setNeedsLayout()
        }
    }

    private func render() {
        let record = store.current
        if currentID != record.id {
            currentID = record.id
            following = true
            anchor = nil
            composer.reset(record.draft, quote: record.quote)
            speech.stopSpeaking(at: .immediate)
        }
        if composer.generating != store.active { composer.generating = store.active }
        if store.phase == .waiting {
            if followUpDelay == nil {
                followUpDelay = Task { [weak self] in
                    try? await Task.sleep(for: .milliseconds(1150))
                    guard !Task.isCancelled, self?.store.phase == .waiting else { return }
                    self?.composer.followUp = true
                }
            }
        } else {
            followUpDelay?.cancel()
            followUpDelay = nil
            if composer.followUp { composer.followUp = false }
        }
        if composer.quote != record.quote { composer.quote = record.quote }
        updateHeader()
        if !store.active || store.phase == .waiting { history.update(store) }
        let w = view.bounds.width
        guard w > 0 else { return }
        feed.rootView = Transcript(messages: record.messages, phase: store.phase, width: w) { [weak self] in
            self?.reply($0)
        }
        measuredHeight =
            record.messages.isEmpty ? 0 : ceil(feed.sizeThatFits(in: CGSize(width: w, height: 1000000)).height)
        feed.view.frame = CGRect(x: 0, y: 0, width: w, height: measuredHeight)
        adjustScroll()
    }

    private var topInset: CGFloat { view.safeAreaInsets.top + (anchor == nil ? 74 : 66) }
    private var bottomInset: CGFloat { max(0, view.bounds.height - composer.frame.minY + 55) }
    private var endY: CGFloat {
        max(-topInset, scroll.contentSize.height - scroll.bounds.height + bottomInset)
    }
    private func adjustScroll() {
        guard scroll.bounds.height > 0 else { return }
        lastBottom = composer.frame.minY
        let visible = max(0, scroll.bounds.height - topInset - bottomInset)
        let total = max(measuredHeight, (anchor ?? 0) + visible)
        let inset = UIEdgeInsets(top: topInset, left: 0, bottom: bottomInset, right: 0)
        settingOffset = true
        scroll.contentInset = inset
        scroll.verticalScrollIndicatorInsets = inset
        scroll.contentSize = CGSize(width: scroll.bounds.width, height: ceil(total))
        if following && !scroll.isDragging && !scroll.isDecelerating {
            scroll.contentOffset = CGPoint(x: 0, y: endY)
        }
        settingOffset = false
        updateJump()
    }
    private func updateJump() {
        jump.isHidden = endY - scroll.contentOffset.y < 56 || measuredHeight == 0
    }
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) { following = false }
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if settingOffset { return }
        if scrollView.isDragging || scrollView.isDecelerating {
            following = endY - scroll.contentOffset.y < 24
        }
        updateJump()
    }
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { settle() }
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate { settle() }
    }
    private func settle() {
        following = endY - scroll.contentOffset.y < 24
        if following { adjustScroll() }
    }
    func scrollToEnd() {
        following = true
        scroll.setContentOffset(CGPoint(x: 0, y: endY), animated: true)
    }
    @objc private func dismissKeyboard() { composer.editor.resignFirstResponder() }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        composer.editor.isFirstResponder
    }
}
