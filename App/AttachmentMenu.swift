import UIKit

/// The panel overlaps the composer. Presenting a new controller would interrupt the keyboard.
final class AttachmentMenu: UIControl {
    private let panel = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
    private let scroll = UIScrollView()
    private var rows: [UIButton] = []
    private let rowHeight: CGFloat = 68

    init(canGenerate: Bool = false, select: @escaping (String) -> Void) {
        super.init(frame: .zero)
        accessibilityViewIsModal = true
        layer.shadowOpacity = 0.1
        layer.shadowRadius = 16
        layer.shadowOffset = CGSize(width: 0, height: 4)
        panel.layer.cornerRadius = 44
        panel.layer.cornerCurve = .continuous
        panel.layer.borderWidth = 0.5
        panel.clipsToBounds = true
        panel.contentView.addSubview(scroll)
        addSubview(panel)
        updateAppearance()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (menu: AttachmentMenu, _) in
            menu.updateAppearance()
        }
        addAction(UIAction { [weak self] _ in self?.dismiss() }, for: .touchUpInside)
        var options = [
            ("相机", ChatIcon.camera), ("照片", ChatIcon.photo), ("文件", ChatIcon.paperclip), ("插件", ChatIcon.plugin),
        ]
        if canGenerate {
            options.insert(("生成图像", UIImage(systemName: "photo.badge.plus") ?? ChatIcon.photo), at: 2)
        }
        for (title, image) in options {
            var config = UIButton.Configuration.plain()
            config.title = title
            config.baseForegroundColor = Nest.ink
            config.contentInsets = .init(top: 0, leading: 84, bottom: 0, trailing: 16)
            let row = UIButton(
                configuration: config,
                primaryAction: UIAction { [weak self] _ in
                    self?.dismiss()
                    select(title)
                })
            row.contentHorizontalAlignment = .leading
            row.accessibilityLabel = title
            let icon = UIImageView(image: image)
            icon.frame = CGRect(x: 24, y: 12, width: 44, height: 44)
            icon.contentMode = .center
            icon.tintColor = Nest.icon
            icon.backgroundColor = UIColor.label.withAlphaComponent(0.065)
            icon.layer.cornerRadius = 22
            row.addSubview(icon)
            scroll.addSubview(row)
            rows.append(row)
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    private func updateAppearance() {
        panel.contentView.backgroundColor = Nest.pair(0xf9f9f9, 0x0e0e0e).withAlphaComponent(0.82)
        panel.layer.borderColor = UIColor.label.withAlphaComponent(0.10).resolvedColor(with: traitCollection).cgColor
    }

    func show(over composer: Composer) {
        guard let container = composer.superview else { return }
        container.addSubview(self)
        translatesAutoresizingMaskIntoConstraints = false
        panel.translatesAutoresizingMaskIntoConstraints = false
        let width = panel.widthAnchor.constraint(equalToConstant: 278)
        let height = panel.heightAnchor.constraint(equalToConstant: contentHeight)
        width.priority = .defaultHigh
        height.priority = .defaultHigh
        NSLayoutConstraint.activate([
            width, height,
            leadingAnchor.constraint(equalTo: container.leadingAnchor),
            trailingAnchor.constraint(equalTo: container.trailingAnchor),
            topAnchor.constraint(equalTo: container.safeAreaLayoutGuide.topAnchor),
            bottomAnchor.constraint(equalTo: container.bottomAnchor),
            panel.leadingAnchor.constraint(equalTo: composer.leadingAnchor),
            panel.bottomAnchor.constraint(equalTo: composer.bottomAnchor),
            panel.widthAnchor.constraint(lessThanOrEqualTo: composer.widthAnchor),
            panel.topAnchor.constraint(greaterThanOrEqualTo: topAnchor),
        ])
        container.layoutIfNeeded()
        alpha = 0
        if !UIAccessibility.isReduceMotionEnabled {
            panel.transform = CGAffineTransform(translationX: -28, y: 36).scaledBy(x: 0.74, y: 0.74)
        }
        UIView.animate(withDuration: 0.24, delay: 0, options: .curveEaseOut) {
            self.alpha = 1
            self.panel.transform = .identity
        }
        UIAccessibility.post(notification: .screenChanged, argument: rows.first)
    }

    private var contentHeight: CGFloat { rowHeight * CGFloat(rows.count) + 24 }

    override func layoutSubviews() {
        super.layoutSubviews()
        scroll.frame = panel.bounds
        scroll.contentSize = CGSize(width: panel.bounds.width, height: contentHeight)
        for (i, row) in rows.enumerated() {
            row.frame = CGRect(x: 0, y: 12 + CGFloat(i) * rowHeight, width: panel.bounds.width, height: rowHeight)
        }
    }
    private func dismiss() {
        isUserInteractionEnabled = false
        UIView.animate(withDuration: 0.14, animations: { self.alpha = 0 }) { _ in self.removeFromSuperview() }
    }
    override func accessibilityPerformEscape() -> Bool {
        dismiss()
        return true
    }
}
