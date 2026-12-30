import UIKit

final class EffortPanel: UIControl {
    static let names = ["即时", "标准", "高", "更高", "深度", "最高"]
    private let title = UILabel()
    let models = UIButton(type: .system)
    private let shadow = UIView()
    private let track = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
    private let fill = UIView()
    private let thumb = UIView()
    private let dots = (0..<6).map { _ in UIView() }
    private let reset = symbol(ChatIcon.reset, "恢复默认", "resetEffort")
    private let bolt = symbol(ChatIcon.bolt, "快速", "fast")
    var onChange: ((Int) -> Void)?
    var dismiss: (() -> Void)?
    var haptics = true
    var adjustable = true {
        didSet {
            for view in [track, reset, bolt, shadow] { view.isHidden = !adjustable }
            title.text = adjustable ? Self.names[level] : "自动"
        }
    }
    var level = 2 {
        didSet {
            title.text = Self.names[level]
            setNeedsLayout()
        }
    }
    override init(frame: CGRect) {
        super.init(frame: frame)
        accessibilityIdentifier = "effortPanel"
        title.textColor = Nest.accent
        title.font = .systemFont(ofSize: 21, weight: .semibold)
        title.textAlignment = .center
        models.tintColor = Nest.placeholder
        models.setTitleColor(Nest.muted, for: .normal)
        models.setImage(ChatIcon.chevron, for: .normal)
        models.semanticContentAttribute = .forceRightToLeft
        models.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        models.accessibilityIdentifier = "models"
        models.showsMenuAsPrimaryAction = true
        reset.tintColor = Nest.placeholder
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
        fill.backgroundColor = Nest.accent
        fill.layer.cornerRadius = 24
        thumb.backgroundColor = .white
        thumb.floating(20)
        [title, models, shadow, track, reset, bolt].forEach { addSubview($0) }
        track.contentView.addSubview(fill)
        for dot in dots {
            track.contentView.addSubview(dot)
            dot.layer.cornerRadius = 6
        }
        track.contentView.addSubview(thumb)
        track.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(tune(_:))))
        track.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tune(_:))))
        bolt.tintColor = Nest.accent
        bolt.addAction(UIAction { [weak self] _ in self?.choose(0) }, for: .touchUpInside)
        reset.addAction(UIAction { [weak self] _ in self?.choose(2) }, for: .touchUpInside)
        addAction(UIAction { [weak self] _ in self?.dismiss?() }, for: .touchUpInside)
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc private func tune(_ gesture: UIGestureRecognizer) {
        let x = gesture.location(in: track).x
        choose(min(5, max(0, Int(((x - 36) * 5 / max(1, track.bounds.width - 72)).rounded()))))
    }
    private func choose(_ n: Int) {
        guard n != level else { return }
        level = n
        onChange?(n)
        if haptics { UISelectionFeedbackGenerator().selectionChanged() }
        UIView.animate(withDuration: 0.15) { self.layoutIfNeeded() }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, y = bounds.height - 72
        track.frame = CGRect(x: 31, y: y, width: w - 62, height: 72)
        shadow.frame = track.frame
        title.frame = CGRect(x: 0, y: y - 70, width: w, height: 26)
        models.frame = CGRect(x: w / 2 - 86, y: y - 49, width: 172, height: 37)
        reset.frame = CGRect(x: w - 75, y: y - 64, width: 44, height: 44)
        bolt.frame = CGRect(x: 31, y: y - 64, width: 44, height: 44)
        let step = (track.bounds.width - 72) / 5
        for (i, dot) in dots.enumerated() {
            dot.frame = CGRect(x: 30 + CGFloat(i) * step, y: 30, width: 12, height: 12)
            dot.backgroundColor = i <= level ? UIColor.white.withAlphaComponent(0.12) : .systemGray3
        }
        let x = 36 + CGFloat(level) * step
        fill.frame = CGRect(x: 12, y: 12, width: x + 12, height: 48)
        thumb.frame = CGRect(x: x - 20, y: 16, width: 40, height: 40)
    }
}
