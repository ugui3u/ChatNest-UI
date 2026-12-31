import UIKit

private final class EffortTrack: UIVisualEffectView {
    var adjust: ((Int) -> Void)?
    override func accessibilityIncrement() { adjust?(1) }
    override func accessibilityDecrement() { adjust?(-1) }
}

final class EffortPanel: UIControl {
    // The service reserves 0 for fast mode. Slider stops use effort values 1...5.
    static let standardLevels = ["轻度", "中", "高", "极高", "最高"]
    let models = UIButton(type: .system)
    private let fast = symbol(ChatIcon.bolt, "快速模式", "fast")
    private let backdrop = UIVisualEffectView(effect: UIBlurEffect(style: .systemThinMaterial))
    private let fade = CAGradientLayer()
    private let shadow = UIView()
    private let track = EffortTrack(effect: UIBlurEffect(style: .systemMaterial))
    private let fill = UIView()
    private let thumb = UIView()
    private let dots = standardLevels.map { _ in UIView() }
    var onChange: ((Int) -> Void)?
    var dismiss: (() -> Void)?
    var haptics = true
    var chatAccent = ChatAccent.black {
        didSet { applyAccent() }
    }
    private(set) var levels = standardLevels
    private(set) var level = 2
    private var lastReasoningLevel = 2
    var isFast: Bool { !levels.isEmpty && level == 0 }
    var levelTitle: String {
        guard !levels.isEmpty else { return "自动" }
        return isFast ? "快速" : levels[level - 1]
    }

    func configure(levels: [String], selection: Int) {
        self.levels = levels
        fast.isHidden = levels.isEmpty
        setLevel(max(0, min(selection, levels.count)))
    }
    private func setLevel(_ value: Int) {
        level = value
        if level > 0 { lastReasoningLevel = level }
        fast.accessibilityTraits = isFast ? [.button, .selected] : .button
        fast.accessibilityValue = isFast ? "已开启" : "已关闭"
        track.accessibilityValue = levelTitle
        applyAccent()
    }
    private func applyAccent() {
        fast.backgroundColor = isFast ? chatAccent.send : .clear
        fast.tintColor = isFast ? chatAccent.buttonInk : chatAccent.send
        fill.backgroundColor = chatAccent.send
        thumb.backgroundColor = chatAccent == .black ? chatAccent.buttonInk : .white
        setNeedsLayout()
    }
    override init(frame: CGRect) {
        super.init(frame: frame)
        accessibilityIdentifier = "effortPanel"
        backdrop.isUserInteractionEnabled = false
        fade.colors = [UIColor.clear.cgColor, UIColor.black.cgColor]
        fade.locations = [0, 0.70]
        backdrop.layer.mask = fade
        models.tintColor = .secondaryLabel
        models.setImage(UIImage(systemName: "chevron.right", withConfiguration:
            UIImage.SymbolConfiguration(pointSize: 13, weight: .bold)), for: .normal)
        models.semanticContentAttribute = .forceRightToLeft
        models.titleLabel?.font = .systemFont(ofSize: 22, weight: .medium)
        models.titleLabel?.adjustsFontSizeToFitWidth = true
        models.titleLabel?.minimumScaleFactor = 0.7
        models.accessibilityIdentifier = "models"
        fast.layer.cornerRadius = 22
        fast.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.choose(self.isFast ? min(self.lastReasoningLevel, self.levels.count) : 0)
        }, for: .touchUpInside)
        shadow.floating(36, strength: 0.15)
        shadow.layer.cornerCurve = .circular
        shadow.isUserInteractionEnabled = false
        shadow.backgroundColor = Nest.nav
        track.layer.borderColor = UIColor.white.withAlphaComponent(0.6).cgColor
        track.layer.borderWidth = 0.8
        track.layer.cornerRadius = 36
        track.clipsToBounds = true
        track.contentView.layer.cornerRadius = 36
        track.contentView.backgroundColor = Nest.nav.withAlphaComponent(0.88)
        fill.layer.cornerRadius = 24
        thumb.floating(20)
        [backdrop, models, fast, shadow, track].forEach { addSubview($0) }
        track.contentView.addSubview(fill)
        for dot in dots {
            track.contentView.addSubview(dot)
            dot.layer.cornerRadius = 6
        }
        track.contentView.addSubview(thumb)
        track.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(tune(_:))))
        track.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tune(_:))))
        track.accessibilityIdentifier = "effortTrack"
        track.accessibilityLabel = "思考强度"
        track.isAccessibilityElement = true
        track.accessibilityTraits = .adjustable
        track.adjust = { [weak self] delta in
            guard let self else { return }
            if self.level + delta > 0 { self.choose(self.level + delta) }
        }
        applyAccent()
        addAction(UIAction { [weak self] _ in self?.dismiss?() }, for: .touchUpInside)
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func tune(_ gesture: UIGestureRecognizer) {
        let x = gesture.location(in: track).x
        let last = levels.count - 1
        let index = Int(((x - 36) * CGFloat(last) / max(1, track.bounds.width - 72)).rounded())
        choose(1 + min(last, max(0, index)))
    }
    private func choose(_ n: Int) {
        guard !levels.isEmpty, (0...levels.count).contains(n), n != level else { return }
        setLevel(n)
        onChange?(n)
        if haptics { UISelectionFeedbackGenerator().selectionChanged() }
        UIView.animate(withDuration: 0.15) { self.layoutIfNeeded() }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width
        let y = bounds.height - 72 - (safeAreaInsets.bottom > 0 ? safeAreaInsets.bottom + Nest.keyboardGap : 0)
        backdrop.frame = CGRect(x: 0, y: y - 108, width: w, height: bounds.height - y + 108)
        fade.frame = backdrop.bounds
        track.bounds.size = CGSize(width: max(72, w - 62), height: 72)
        track.center = CGPoint(x: w / 2, y: y + 36)
        shadow.bounds = track.bounds
        shadow.center = track.center
        fast.bounds.size = CGSize(width: 44, height: 44)
        fast.center = CGPoint(x: 53, y: y - 42)
        models.bounds.size = CGSize(width: max(0, w - 150), height: 54)
        models.center = CGPoint(x: w / 2, y: y - 42)
        let step = (track.bounds.width - 72) / CGFloat(max(1, levels.count - 1))
        // Keep the previous stop visible as a hint while the bolt is active.
        let stop = min(lastReasoningLevel, max(1, levels.count))
        for (i, dot) in dots.enumerated() {
            dot.isHidden = i >= levels.count || (isFast && i == stop - 1)
            if dot.isHidden { continue }
            dot.frame = CGRect(x: 30 + CGFloat(i) * step, y: 30, width: 12, height: 12)
            dot.backgroundColor = i < level ? chatAccent.buttonInk.withAlphaComponent(0.16) : .systemGray3
        }
        let x = 36 + CGFloat(stop - 1) * step
        fill.alpha = isFast ? 0.15 : 1
        thumb.alpha = isFast ? 0.65 : 1
        fill.frame = CGRect(x: 12, y: 12, width: x + 12, height: 48)
        thumb.frame = CGRect(x: x - 20, y: 16, width: 40, height: 40)
    }

    // Both the label and slider emerge from the model name in the composer.
    func setExpanded(_ expanded: Bool, from button: UIButton) {
        let source: UIView = button.titleLabel ?? button
        let origin = source.convert(CGPoint(x: source.bounds.midX, y: source.bounds.midY), to: self)
        for part in [models, fast, shadow, track] {
            let move = CGAffineTransform(translationX: origin.x - part.center.x, y: origin.y - part.center.y)
            part.transform = expanded || UIAccessibility.isReduceMotionEnabled ? .identity :
                move.scaledBy(x: part === models ? 0.68 : 0.25, y: part === models ? 0.68 : 0.46)
        }
        alpha = expanded ? 1 : 0
    }
}

/// Selection stays local until Done. Dragging the sheet away leaves the chat unchanged.
final class ModelPickerController: UIViewController, UISheetPresentationControllerDelegate {
    private let heading = UILabel()
    private let scroll = UIScrollView()
    private let done = UIButton(type: .system)
    private var rows: [(button: UIButton, check: UIImageView)] = []
    private let options: [HarnessModel]
    private var selection: String?
    var onFinish: ((_ confirmed: Bool, _ model: String?) -> Void)?

    init(options: [HarnessModel], selection: String?) {
        self.options = options
        self.selection = selection
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .pageSheet
        if let sheet = sheetPresentationController {
            sheet.detents = [.custom(identifier: .init("modelList")) { $0.maximumDetentValue * 0.70 }, .large()]
            sheet.prefersGrabberVisible = true
            sheet.delegate = self
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.accessibilityIdentifier = "modelSheet"
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.accessibilityIdentifier = "modelList"
        view.addSubview(scroll)
        heading.text = "选择模型"
        heading.font = .systemFont(ofSize: 17, weight: .semibold)
        heading.textAlignment = .center
        heading.textColor = Nest.ink
        heading.accessibilityTraits = .header
        view.addSubview(heading)
        let names = ["默认"] + options.map { ChatPresentation.modelDisplayName($0.id) }
        for (i, name) in names.enumerated() {
            let row = UIButton(type: .system)
            row.setTitle(name, for: .normal)
            row.setTitleColor(Nest.ink, for: .normal)
            row.titleLabel?.font = .systemFont(ofSize: 17)
            row.contentHorizontalAlignment = .left
            let check = UIImageView(image: UIImage(systemName: "checkmark",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)))
            check.tintColor = Nest.ink
            check.contentMode = .scaleAspectFit
            check.translatesAutoresizingMaskIntoConstraints = false
            row.addSubview(check)
            NSLayoutConstraint.activate([
                check.trailingAnchor.constraint(equalTo: row.trailingAnchor),
                check.centerYAnchor.constraint(equalTo: row.centerYAnchor)
            ])
            row.addAction(UIAction { [weak self] _ in
                guard let self else { return }
                self.selection = i == 0 ? nil : self.options[i - 1].id
                self.updateSelection()
            }, for: .touchUpInside)
            rows.append((row, check))
            scroll.addSubview(row)
        }
        updateSelection()
        done.setTitle("完成", for: .normal)
        done.titleLabel?.font = .systemFont(ofSize: 17, weight: .medium)
        done.backgroundColor = ChatAccent.black.send
        done.setTitleColor(ChatAccent.black.buttonInk, for: .normal)
        done.layer.cornerRadius = 24
        done.accessibilityIdentifier = "modelDone"
        done.addAction(UIAction { [weak self] _ in
            guard let self else { return }
            self.dismiss(animated: true) { self.onFinish?(true, self.selection) }
        }, for: .touchUpInside)
        view.addSubview(done)
    }

    private func updateSelection() {
        for (i, row) in rows.enumerated() {
            let selected = i == 0 ? selection == nil : options[i - 1].id == selection
            row.button.accessibilityTraits = selected ? [.button, .selected] : .button
            row.check.isHidden = !selected
        }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let w = view.bounds.width, h = view.bounds.height
        heading.frame = CGRect(x: 0, y: 16, width: w, height: 44)
        done.frame = CGRect(x: 24, y: h - max(24, view.safeAreaInsets.bottom) - 48, width: w - 48, height: 48)
        scroll.frame = CGRect(x: 0, y: 72, width: w, height: max(0, done.frame.minY - 88))
        for (i, row) in rows.enumerated() {
            row.button.frame = CGRect(x: 24, y: CGFloat(i) * 56, width: w - 48, height: 56)
        }
        scroll.contentSize = CGSize(width: w, height: CGFloat(rows.count) * 56)
    }

    func presentationControllerDidDismiss(_ presentationController: UIPresentationController) {
        onFinish?(false, nil)
    }
}
