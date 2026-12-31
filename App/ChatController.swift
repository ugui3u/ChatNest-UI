import UIKit
import SwiftUI
import Combine
import AVFoundation

// The keyboard guide moves the composer inside this view after the parent
// controller's layout pass. Read its frame only once its siblings are laid out.
final class ChatCanvas: UIView {
    var didLayout: (() -> Void)?

    override func layoutSubviews() {
        super.layoutSubviews()
        didLayout?()
    }
}

final class ChatController: UIViewController, UIScrollViewDelegate, UIGestureRecognizerDelegate {
    let store: ChatStore
    let composer = Composer()
    let history = Drawer()
    var recentSearches: [UUID] = []
    private var followUpDelay: Task<Void, Never>?
    let effort = EffortPanel()
    var followsDefaultModel: Bool?
    var openingModelPicker = false
    #if CHATNEST_PRIVATE
    var pairedModelRefresh: Task<Void, Never>?
    #endif
    let speech = AVSpeechSynthesizer()
    // The transcript and composer slide together, underneath the fixed navigation controls.
    let chatCanvas = ChatCanvas()
    let projectShade = UIView()
    var projectHost: UIHostingController<ProjectHub>?
    let chatPan = PageBackPan()
    var chatReturn: AnyCancellable?
    var inProjectChat: Bool { chatReturn != nil }
    var returningToProject = false
    let scroll = UIScrollView()
    let feed = UIHostingController(rootView: Transcript())
    lazy var greeting = UIHostingController(rootView: Greeting(preferences: workspace.preferences))
    let topFade = Fade(top: true)
    let bottomFade = Fade(top: false)
    let leftGlass = NavigationInk.glass(radius: Nest.radius)
    let left = symbol(ChatIcon.menu, "历史会话", "drawer")
    let right = NavigationInk.glass(radius: Nest.radius)
    let projectButton = UIButton(type: .system)
    private var projectBadge: (name: String, icon: Int)?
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
    private var historyPage = 0
    private lazy var importedDetails = ImportedMessageDetails.local()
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
        chatCanvas.backgroundColor = Nest.canvas
        chatCanvas.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(chatCanvas)
        NSLayoutConstraint.activate([
            chatCanvas.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            chatCanvas.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            chatCanvas.topAnchor.constraint(equalTo: view.topAnchor),
            chatCanvas.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        chatCanvas.addSubview(scroll)
        embed(feed, in: scroll)
        feed.safeAreaRegions = []
        embed(greeting, in: chatCanvas)
        greeting.safeAreaRegions = []
        [topFade, bottomFade, projectButton, jump, composer].forEach { chatCanvas.addSubview($0) }
        chatCanvas.didLayout = { [weak self] in self?.layoutTranscript() }
        [tabs, leftGlass, left, right, effort].forEach { view.addSubview($0) }
        projectButton.tintColor = Nest.ink
        projectButton.accessibilityIdentifier = "currentProject"
        projectButton.addAction(UIAction { [weak self] _ in
            guard let self, let key = self.store.current.projectKey else { return }
            if self.inProjectChat { self.returnToProject(); return }
            if self.workspace.preferences.value.projects?[key] == nil {
                let dialog = UIAlertController(title:"该项目已不可用", message:"可以移出项目，继续普通聊天。",preferredStyle:.alert)
                dialog.addAction(UIAlertAction(title:"取消",style:.cancel))
                let id = self.store.selected
                dialog.addAction(UIAlertAction(title:"移出项目",style:.default){ [weak self] _ in self?.store.assignProject(nil,to:id) })
                self.present(dialog,animated:true)
            } else {
                self.openCard(.projects, initialProject:key)
            }
        },for:.touchUpInside)
        installBar()
        installControls()
        embed(extra, in: view)
        configureWorkspace()
        embed(history, in: view)
        history.installSwipe(on: view, scroll: scroll)
        let tap = UITapGestureRecognizer(target: self, action: #selector(dismissKeyboard))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        scroll.addGestureRecognizer(tap)
        NotificationCenter.default.addObserver(self, selector: #selector(refreshMessageTimes(_:)),
                                               name: UIApplication.significantTimeChangeNotification, object: nil)
        store.changed = { [weak self] in
            guard let self else { return }
            self.render()
            if self.store.phase != .writing { self.projectHost?.rootView.updates.send() }
            self.saveSession()
        }
        configureHarness()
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
        jump.translatesAutoresizingMaskIntoConstraints = false
        barHeight = composer.heightAnchor.constraint(equalToConstant: Nest.compact)
        barSide = composer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: Nest.margin)
        let follow = composer.bottomAnchor.constraint(equalTo: guide.topAnchor, constant: -Nest.keyboardGap)
        follow.priority = .defaultHigh
        // Start lifting on the first interactive frame, even before the keyboard reaches the tab strip.
        let lift = UILayoutGuide()
        view.addLayoutGuide(lift)
        NSLayoutConstraint.activate([
            barHeight, barSide, composer.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            jump.centerXAnchor.constraint(equalTo: composer.centerXAnchor),
            jump.bottomAnchor.constraint(equalTo: composer.topAnchor, constant: -13.67),
            jump.widthAnchor.constraint(equalToConstant: 36),
            jump.heightAnchor.constraint(equalToConstant: 36),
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
            self.barSide.constant = self.composer.sideInset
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
            let file = self.composer.file
            guard file != nil || self.store.current.quote != nil || !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            self.following = true
            self.anchor = self.historyPage == 0 && self.measuredHeight > 0 && self.store.current.messages.count + 2 <= ChatPresentation.pageSize
                ? self.measuredHeight + 24 : nil
            self.composer.reset("")
            self.store.send(input, attachment: file)
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.bounds.width, h = view.bounds.height
        let safe = view.safeAreaInsets
        history.view.frame = view.bounds
        topFade.frame = CGRect(x: 0, y: 0, width: w, height: safe.top + 60)
        if testingLayout {
            // XCUITest's keyboard frame can exclude the Chinese candidate strip.
            let keyboardTop = view.keyboardLayoutGuide.layoutFrame.minY
            composer.attachment.accessibilityValue = String(Double(keyboardTop))
        }
        // Only veil the tab strip. The composer samples the conversation directly.
        let fadeHeight = max(18, safe.bottom) + Nest.restingGap + 64
        bottomFade.frame = CGRect(x: 0, y: h - fadeHeight, width: w, height: fadeHeight)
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
        let margin = w - right.frame.minX + 6
        projectButton.frame = CGRect(x: margin, y: safe.top, width: max(0, w - 2 * margin), height: 44)
        voice.frame = CGRect(x: more.isHidden ? 0 : 1.67, y: 0, width: 44, height: 44)
        // The two SVGs have different optical centers inside the same control.
        more.frame = CGRect(x: temporaryChat ? 55 : 56.67, y: temporaryChat ? 0 : 0.5, width: 44, height: 44)
    }

    private func layoutTranscript() {
        let w = chatCanvas.bounds.width, h = chatCanvas.bounds.height
        scroll.frame = chatCanvas.bounds
        let top = composer.frame.minY
        let titleY = workspace.keyboardUp ? (view.safeAreaInsets.top + 44 + top) / 2 : h / 2
        greeting.view.frame = CGRect(x: 0, y: titleY - 48, width: w, height: 96)
        if previousWidth != w {
            previousWidth = w
            render()
        } else if lastBottom != top {
            adjustScroll()
        }
    }

    private func updateProjectButton() {
        projectButton.isHidden = store.current.projectKey == nil
        guard let key = store.current.projectKey else { return }
        let prefs = workspace.preferences.value
        let info = prefs.info(key)
        let name = prefs.projects?[key] != nil ? info.name : "项目不可用"
        guard projectBadge?.name != name || projectBadge?.icon != info.icon else { return }
        projectBadge = (name, info.icon)
        let glyph = ProjectInfo.icons.indices.contains(info.icon) ? ProjectInfo.icons[info.icon] : .sdkFolderDocumentsFinder
        var config = UIButton.Configuration.plain()
        config.image = UIImage(resource: glyph).preparingThumbnail(of: CGSize(width: 18, height: 18))?
            .withRenderingMode(.alwaysTemplate)
        config.imagePadding = 5
        config.contentInsets = .zero
        config.titleLineBreakMode = .byTruncatingTail
        config.attributedTitle = AttributedString(name, attributes: AttributeContainer([.font: UIFont.systemFont(ofSize: 17, weight: .semibold)]))
        projectButton.configuration = config
        projectButton.accessibilityLabel = name
    }

    func updateHeader() {
        updateProjectButton()
        let empty = store.current.messages.isEmpty
        let expanded = composer.expanded
        let hideMore = empty && (inProjectChat || !expanded)
        more.isAccessibilityElement = !hideMore
        if more.isHidden != hideMore {
            more.isHidden = hideMore
            view.setNeedsLayout()
        }
        more.setImage(empty ? ChatIcon.incognito : ChatIcon.ellipsis, for: .normal)
        more.accessibilityLabel = empty ? "临时聊天" : "更多"
        more.showsMenuAsPrimaryAction = !empty
        updateTabVisibility()
        greeting.view.isHidden = !empty || inProjectChat
        greeting.view.isUserInteractionEnabled = false
        topFade.isHidden = empty
        if empty && greeting.rootView.preferences !== workspace.preferences {
            greeting.rootView.preferences = workspace.preferences
        }
        if lastExpanded != expanded {
            lastExpanded = expanded
            view.setNeedsLayout()
        }
    }

    func beginQuote(_ text: String) {
        let snippet = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !snippet.isEmpty else { return }
        // A previous send may have padded the transcript below the last reply.
        // Drop that padding before the keyboard and the inline quote change the viewport.
        anchor = nil
        following = true
        historyPage = 0
        scroll.setContentOffset(scroll.contentOffset, animated: false)
        store.quote(String(decoding: snippet.utf16.prefix(16000), as: UTF16.self))
        composer.focus()
        view.layoutIfNeeded()
        adjustScroll()
    }

    private func turnPage(_ offset: Int) {
        guard !store.active, offset >= 0 else { return }
        let movingBack = offset > historyPage
        historyPage = offset
        anchor = nil
        following = movingBack
        render()
        if !movingBack { scroll.contentOffset = CGPoint(x: 0, y: -topInset) }
    }

    @objc private func refreshMessageTimes(_ notification: Notification) {
        render()
    }

    private func render() {
        let record = store.current
        if store.active || currentID != record.id { historyPage = 0 }
        if currentID != record.id {
            workspace.dictation?.cancel()
            currentID = record.id
            if record.messages.isEmpty {
                let next = ((workspace.defaults?.integer(forKey: "greetingVariation") ?? greeting.rootView.variation) + 1) % 3
                greeting.rootView.variation = next
                workspace.defaults?.set(next, forKey: "greetingVariation")
            }
            following = true
            anchor = nil
            composer.reset(record.draft, quote: record.quote)
            speech.stopSpeaking(at: .immediate)
        }
        if composer.hasConversation != !record.messages.isEmpty { composer.hasConversation = !record.messages.isEmpty }
        if composer.generating != store.active { composer.generating = store.active }
        let previewingImage = store.active && (store.response.pending?.generatingImage == true || store.response.pending?.imagePreview == true ||
            (store.phase == .writing && record.messages.last?.activity?.imagePreview == true))
        if composer.previewingImage != previewingImage { composer.previewingImage = previewingImage }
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
        let page = ChatPresentation.page(count: record.messages.count, offset: historyPage)
        let offset = historyPage
        feed.rootView = Transcript(
            accent: workspace.chatAccent, messages: record.messages[page].map(importedDetails.display), branch: record.branch,
            parentTitle: record.branch.flatMap { branch in store.items.first { $0.id == branch.parent }?.title },
            pageStart: page.lowerBound,
            previousSentAt: page.lowerBound > 0 ? importedDetails.display(record.messages[page.lowerBound - 1]).sentAt : nil,
            phase: store.phase, progress: store.progress,
            pending: store.response.pending,
            resize: { [weak self] in self?.following = false },
            heightChanged: { [weak self] h in
                guard let self, abs(self.measuredHeight - ceil(h)) >= 1 else { return }
                self.measuredHeight = ceil(h)
                self.feed.view.frame.size.height = ceil(h)
                self.adjustScroll()
            }, failure: store.failure, width: w,
            earlier: page.lowerBound > 0 ? { [weak self] in self?.turnPage(offset + 1) } : nil,
            later: offset > 0 ? { [weak self] in self?.turnPage(offset - 1) } : nil
        ) { [weak self] in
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
        jump.isHidden = historyPage == 0 && (endY - scroll.contentOffset.y < 56 || measuredHeight == 0)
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
        if historyPage > 0 {
            historyPage = 0
            following = true
            render()
            return
        }
        following = true
        scroll.setContentOffset(CGPoint(x: 0, y: endY), animated: true)
    }
    @objc private func dismissKeyboard() { composer.editor.resignFirstResponder() }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        composer.editor.isFirstResponder
    }
}
