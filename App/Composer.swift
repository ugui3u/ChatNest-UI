import UIKit

final class Composer: UIView, UITextViewDelegate {
    let editor = UITextView()
    let attachment = symbol(ChatIcon.attachment, "附件", "attach")
    let mic = symbol(ChatIcon.mic, "麦克风", "mic")
    let submit = symbol(ChatIcon.send, "发送", "send")
    let model = UIButton(type: .system)
    let preview = UIButton(type: .system)
    private let closeQuote = UIImageView(image: UIImage(resource: .sdkXCrossed))
    private let hint = UILabel()
    private let surface = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
    private var resetting = false
    private var previousWidth: CGFloat = 0
    private var desired: CGFloat = Nest.compact
    var heightChanged: ((CGFloat, Bool) -> Void)?
    var onSend: ((String) -> Void)?
    var onEdit: ((String) -> Void)?
    var onFocus: (() -> Void)?
    var onCancelQuote: (() -> Void)?
    var generating = false { didSet { refresh() } }
    var followUp = false { didSet { refresh() } }
    var quote: String? { didSet { refresh() } }
    private(set) var expanded = false
    private var hasContent: Bool {
        !editor.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var hasAction: Bool { generating || hasContent }
    private var quoteHeight: CGFloat { quote == nil ? 0 : 32 }

    override init(frame: CGRect) {
        super.init(frame: frame)
        floating(23, strength: 0.14)
        surface.clipsToBounds = true
        surface.layer.cornerCurve = .continuous
        surface.isUserInteractionEnabled = false
        editor.backgroundColor = .clear
        editor.font = .systemFont(ofSize: Nest.body)
        editor.textColor = Nest.ink
        editor.contentInsetAdjustmentBehavior = .never
        editor.textContainerInset = .zero
        editor.textContainer.lineFragmentPadding = 0
        editor.delegate = self
        editor.isScrollEnabled = false
        editor.accessibilityIdentifier = "editor"
        editor.keyboardDismissMode = .interactive
        editor.adjustsFontForContentSizeCategory = false
        hint.textColor = Nest.placeholder
        hint.font = editor.font
        hint.isUserInteractionEnabled = false
        model.tintColor = Nest.icon
        model.setImage(ChatIcon.boltSmall, for: .normal)
        model.contentHorizontalAlignment = .left
        model.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        model.titleLabel?.adjustsFontSizeToFitWidth = true
        model.titleLabel?.minimumScaleFactor = 0.8
        model.accessibilityIdentifier = "model"
        var style = UIButton.Configuration.plain()
        style.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 26)
        style.image = ChatIcon.quote
        style.imagePadding = 6
        style.titleLineBreakMode = .byTruncatingTail
        style.baseForegroundColor = Nest.bubbleInk
        style.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var result = attributes
            result.font = .systemFont(ofSize: 15, weight: .medium)
            return result
        }
        preview.configuration = style
        preview.accessibilityHint = "轻点取消引用"
        closeQuote.tintColor = Nest.muted
        preview.addSubview(closeQuote)
        preview.contentHorizontalAlignment = .left
        preview.accessibilityIdentifier = "cancelQuote"
        preview.addAction(UIAction { [weak self] _ in self?.onCancelQuote?() }, for: .touchUpInside)
        submit.backgroundColor = Nest.accent
        submit.tintColor = .white
        submit.layer.cornerRadius = 16
        submit.addAction(
            UIAction { [weak self] _ in
                guard let self else { return }
                if !self.generating && self.editor.markedTextRange != nil { return }
                self.onSend?(self.editor.text)
            }, for: .touchUpInside)
        [surface, editor, hint, attachment, mic, submit, model, preview].forEach { addSubview($0) }
        let tap = UITapGestureRecognizer(target: self, action: #selector(focus))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        addGestureRecognizer(tap)
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc func focus() { editor.becomeFirstResponder() }
    func reset(_ draft: String, quote: String? = nil) {
        resetting = true
        defer { resetting = false }
        editor.resignFirstResponder()
        editor.text = draft
        expanded = !draft.isEmpty || quote != nil
        if self.quote != quote { self.quote = quote }
        refresh(animated: true)
    }
    func textViewDidBeginEditing(_ textView: UITextView) {
        expanded = true
        refresh(animated: true)
        onFocus?()
    }
    func textViewDidEndEditing(_ textView: UITextView) {
        guard !resetting else { return }
        if textView.markedTextRange == nil { onEdit?(textView.text) }
        // Keep the toolbar expanded on interactive dismissal, even with an empty draft.
        // Sending or switching conversations resets it explicitly.
        refresh()
    }
    func textViewDidChange(_ textView: UITextView) {
        guard !resetting else { return }
        if textView.markedTextRange == nil { onEdit?(textView.text) }
        refresh()
        if editor.isScrollEnabled {
            DispatchQueue.main.async { [weak self] in self?.revealCaret() }
        }
    }
    // The last edit can also change the viewport height. Measure after the bar has laid out.
    func revealCaret() {
        guard editor.isScrollEnabled, editor.markedTextRange == nil,
            let selection = editor.selectedTextRange, selection.isEmpty,
            !editor.isDragging, !editor.isDecelerating
        else { return }
        editor.layoutIfNeeded()
        let caret = editor.caretRect(for: selection.end)
        if !editor.bounds.contains(caret) {
            editor.scrollRectToVisible(caret, animated: false)
        }
    }
    func textViewDidChangeSelection(_ textView: UITextView) {
        submit.isEnabled = generating || textView.markedTextRange == nil
    }
    // Count wrapped fragments without mutating marked text, selection or the live TextKit stack.
    private func visualLineCount(width: CGFloat) -> CGFloat {
        if editor.text.isEmpty || !expanded { return 1 }
        let text = NSTextStorage(attributedString: editor.attributedText)
        let layout = NSLayoutManager()
        let box = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
        box.lineFragmentPadding = 0
        layout.addTextContainer(box)
        text.addLayoutManager(layout)
        layout.ensureLayout(for: box)
        var lines: CGFloat = editor.text.hasSuffix("\n") ? 1 : 0
        layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: box)) { _, _, _, _, stop in
            lines += 1
            if lines > 6 { stop.pointee = true }
        }
        return max(1, lines)
    }

    private func refresh(animated: Bool = false) {
        hint.text = generating ? (followUp ? "跟进" : "发送消息") : "有问题，随便问"
        hint.textAlignment = (expanded || generating) ? .left : .center
        hint.isHidden = !editor.text.isEmpty
        model.isHidden = !expanded
        preview.isHidden = quote == nil
        if preview.configuration?.title != quote {
            preview.configuration?.title = quote
            preview.accessibilityLabel = quote
        }
        submit.isHidden = !hasAction
        submit.isEnabled = generating || editor.markedTextRange == nil
        submit.accessibilityIdentifier = generating ? "stop" : "send"
        submit.accessibilityLabel = generating ? "停止生成" : "发送"
        submit.setImage(generating ? ChatIcon.stop : ChatIcon.send, for: .normal)
        let fill = expanded ? (editor.text.isEmpty ? Nest.expanded : Nest.typing) : Nest.bar
        surface.contentView.backgroundColor = fill.withAlphaComponent(0.87)
        let width = max(1, bounds.width - 32)
        let rows = visualLineCount(width: width)
        let limit: CGFloat = (window?.bounds.height ?? 874) < 720 ? 4 : 6
        editor.isScrollEnabled = expanded && rows > limit
        let height = (expanded ? 92 + (min(limit, rows) - 1) * Nest.editorLine : Nest.compact) + quoteHeight
        setNeedsLayout()
        if desired != height {
            desired = height
            heightChanged?(height, animated)
        }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, h = bounds.height
        if previousWidth != w { previousWidth = w; refresh() }
        surface.frame = bounds
        surface.layer.cornerRadius = expanded ? 20 : 23
        let cy = h - 23
        let inset: CGFloat = expanded ? 16 : 46
        let textWidth = w - inset * 2 - (!expanded && hasAction ? 40 : 0)
        editor.frame = CGRect(
            x: inset, y: quoteHeight + (expanded ? 14 : 12),
            width: max(1, textWidth), height: expanded ? max(23, h - quoteHeight - 68) : 23)
        hint.frame = editor.frame
        preview.frame = CGRect(x: 16, y: 4, width: max(1, w - 32), height: 30)
        closeQuote.frame = CGRect(x: preview.bounds.width - 20, y: 6, width: 18, height: 18)
        attachment.frame = CGRect(x: 1, y: cy - 22, width: 44, height: 44)
        model.frame = CGRect(x: 56, y: cy - 22, width: min(170, max(0, w - 56 - (hasAction ? 88 : 46))), height: 44)
        mic.frame = CGRect(x: w - 45 - (hasAction ? 41 : 0), y: cy - 22, width: 44, height: 44)
        submit.frame = CGRect(x: w - 23 - 16, y: cy - 16, width: 32, height: 32)
    }
}

extension Composer: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        touch.view === self
    }
}
