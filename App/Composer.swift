import UIKit
import SwiftUI

final class Composer: UIView, UITextViewDelegate {
    let editor = UITextView()
    private var recordingBar: UIView?
    private let partial = UILabel()
    private let rotatingGlyph = UIImageView(image: ChatIcon.attachment)
    private var visibleTranscript = ""
    private var showingText: Bool {
        recordingBar == nil ? expanded : !editor.text.isEmpty || !visibleTranscript.isEmpty
    }
    var sideInset: CGFloat { editor.isFirstResponder ? 12 : Nest.margin }
    private var previousInset: CGFloat = Nest.margin

    // The recording row stays anchored to the bottom while the text row folds above it.
    // Keep the actual editor as first responder. Hiding it would dismiss the keyboard.
    func showDictation(_ session: DictationSession?) {
        let animate = window != nil && !UIAccessibility.isReduceMotionEnabled
        let outgoing = recordingBar
        let opening = session != nil
        let controls = [hint, model, mic, submit] as [UIView]
        if animate && opening {
            for control in controls where !control.isHidden {
                guard let copy = control.snapshotView(afterScreenUpdates: false) else { continue }
                copy.frame = control.frame
                copy.isUserInteractionEnabled = false
                copy.accessibilityElementsHidden = true
                copy.autoresizingMask = control === hint ? [.flexibleWidth] : [.flexibleTopMargin]
                addSubview(copy)
                UIView.animate(withDuration: 0.105, animations: {
                    copy.alpha = 0
                    if control === self.mic { copy.transform = CGAffineTransform(translationX: -30, y: 0) }
                }, completion: { _ in copy.removeFromSuperview() })
            }
        }
        outgoing?.accessibilityElementsHidden = true
        outgoing?.isUserInteractionEnabled = false
        recordingBar = nil
        visibleTranscript = ""
        partial.attributedText = nil
        if let session {
            let bar = UIHostingConfiguration { [chatAccent] in
                DictationBar(session: session, accent: chatAccent, rotatingPlus: true)
            }
                .margins(.all, 0).makeContentView()
            bar.frame = CGRect(x: 0, y: bounds.height - 46, width: bounds.width, height: 46)
            bar.autoresizingMask = [.flexibleWidth, .flexibleTopMargin]
            bar.alpha = animate ? 0 : 1
            recordingBar = bar
            addSubview(bar)
            session.preview = { [weak self, weak bar] value in
                guard let self, let bar, self.recordingBar === bar else { return }
                self.previewDictation(value)
            }
            previewDictation("")
        }
        // The glyph crosses the two toolbars, but only the active toolbar owns touches.
        rotatingGlyph.isHidden = false
        bringSubviewToFront(rotatingGlyph)
        attachment.alpha = 0
        attachment.isHidden = opening
        func restorePlus() {
            guard recordingBar == nil else { return }
            rotatingGlyph.isHidden = true
            attachment.alpha = 1
        }
        let rotation = CGAffineTransform(rotationAngle: opening ? -.pi / 4 : 0)
        refresh(animated: animate)
        layoutIfNeeded()
        guard animate else {
            rotatingGlyph.transform = rotation
            restorePlus()
            outgoing?.removeFromSuperview()
            return
        }
        let stretch = CAKeyframeAnimation(keyPath: "transform.scale.x")
        stretch.values = [1, 1.036, 1.022, 1.005, 1]
        stretch.keyTimes = [0, 0.18, 0.4, 0.72, 1]
        stretch.duration = 0.24
        stretch.calculationMode = .cubic
        layer.add(stretch, forKey: "dictationStretch")
        UIView.animate(withDuration: 0.21, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.rotatingGlyph.transform = rotation
        } completion: { _ in restorePlus() }
        if let bar = recordingBar {
            UIView.animate(withDuration: 0.16, delay: 0.075, options: [.allowUserInteraction]) { bar.alpha = 1 }
        } else {
            UIView.animate(withDuration: 0.15, animations: { outgoing?.alpha = 0 },
                           completion: { _ in outgoing?.removeFromSuperview() })
            let returning = editor.text.isEmpty ? controls + [editor] : controls
            for control in returning where !control.isHidden {
                let fade = CABasicAnimation(keyPath: "opacity")
                fade.fromValue = 0
                fade.toValue = 1
                fade.duration = 0.14
                fade.fillMode = .backwards
                fade.beginTime = CACurrentMediaTime() + (control === model ? 0.025 : 0.09)
                control.layer.add(fade, forKey: "dictationReturn")
            }
            if !hasAction {
                let slide = CABasicAnimation(keyPath: "transform.translation.x")
                slide.fromValue = -34
                slide.toValue = 0
                slide.duration = 0.22
                slide.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                mic.layer.add(slide, forKey: "dictationMic")
            }
        }
    }

    // Never write provisional words into drafts, backups or the text being sent.
    private func previewDictation(_ value: String) {
        visibleTranscript = value
        let line = NSMutableAttributedString(attributedString: editor.attributedText)
        line.addAttribute(.foregroundColor, value: Nest.placeholder, range: NSRange(location: 0, length: line.length))
        line.append(NSAttributedString(string: dictationSuffix(value), attributes: typing))
        let range = NSRange(location: line.length - value.utf16.count, length: value.utf16.count)
        line.addAttribute(.foregroundColor, value: Nest.accent, range: range)
        if line.length > 0 {
            line.append(NSAttributedString(string: "▏", attributes: [.font: UIFont.systemFont(ofSize: Nest.body), .foregroundColor: Nest.accent]))
        }
        partial.attributedText = line
        partial.accessibilityLabel = String(line.string.dropLast())
        if !value.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) { [weak self] in
                guard let self, self.recordingBar != nil, self.visibleTranscript == value else { return }
                line.addAttribute(.foregroundColor, value: Nest.placeholder, range: range)
                self.partial.attributedText = line
            }
            refresh(animated: !UIAccessibility.isReduceMotionEnabled)
        }
    }

    private func dictationSuffix(_ text: String) -> String {
        guard !text.isEmpty, let last = draftText.last, !last.isWhitespace else { return text }
        return " " + text
    }
    let attachment = symbol(ChatIcon.attachment, "附件", "attach")
    let mic = symbol(ChatIcon.mic, "麦克风", "mic")
    let submit = symbol(ChatIcon.send, "发送", "send")
    var chatAccent = ChatAccent.black {
        didSet { updateSubmitColors() }
    }
    private func updateSubmitColors() {
        submit.backgroundColor = chatAccent.send
        submit.tintColor = chatAccent.buttonInk
    }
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
    var hasConversation = false { didSet { refresh() } }
    var previewingImage = false { didSet { refresh() } }
    var followUp = false { didSet { refresh() } }
    var file: ChatAttachment? { didSet { refresh() } }
    private var prefixLength = 0
    var draftText: String {
        let value = editor.attributedText.string as NSString
        return value.substring(from: min(prefixLength, value.length))
    }
    var quote: String? {
        didSet {
            if !resetting && quote != oldValue { populate(draftText) }
        }
    }
    private var typing: [NSAttributedString.Key: Any] {
        [.foregroundColor: Nest.ink, .font: UIFont.systemFont(ofSize: Nest.body)]
    }
    private func populate(_ draft: String) {
        let line = NSMutableAttributedString()
        if let quote {
            let icon = NSTextAttachment()
            icon.image = ChatIcon.quote.withTintColor(Nest.attachmentInk, renderingMode: .alwaysOriginal)
            icon.bounds = CGRect(x: 0, y: -2, width: 16, height: 16)
            line.append(NSAttributedString(attachment: icon))
            line.append(NSAttributedString(string: " “\(quote)” ", attributes: [
                .foregroundColor: Nest.attachmentInk, .font: UIFont.systemFont(ofSize: Nest.body)
            ]))
            expanded = true
        }
        prefixLength = line.length
        line.append(NSAttributedString(string: draft, attributes: typing))
        editor.attributedText = line
        editor.selectedRange = NSRange(location: line.length, length: 0)
        editor.typingAttributes = typing
        refresh()
        if expanded { DispatchQueue.main.async { [weak self] in self?.revealCaret() } }
    }

    // Keep quoted material out of the editable draft, even for a multi-unit selection.
    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        guard recordingBar == nil else { return false }
        guard range.location < prefixLength else { return true }
        let removed = max(0, NSMaxRange(range) - prefixLength)
        let rest = (draftText as NSString).substring(from: removed)
        quote = nil
        populate(text + rest)
        editor.selectedRange = NSRange(location: (text as NSString).length, length: 0)
        onEdit?(draftText)
        onCancelQuote?()
        return false
    }
    private(set) var expanded = false
    private var hasContent: Bool {
        file != nil || quote != nil || !editor.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var hasAction: Bool { generating || hasContent }
    private var fileHeight: CGFloat { file == nil ? 0 : 32 }

    override init(frame: CGRect) {
        super.init(frame: frame)
        floating(23, strength: 0.14)
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Composer, _) in self.refresh() }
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
        rotatingGlyph.tintColor = Nest.icon
        rotatingGlyph.isHidden = true
        rotatingGlyph.isUserInteractionEnabled = false
        rotatingGlyph.isAccessibilityElement = false
        addSubview(rotatingGlyph)
        partial.accessibilityIdentifier = "dictationPreview"
        partial.numberOfLines = 0
        partial.lineBreakMode = .byTruncatingHead
        partial.isUserInteractionEnabled = false
        hint.textColor = Nest.placeholder
        hint.font = editor.font
        hint.isUserInteractionEnabled = false
        hint.isAccessibilityElement = false
        model.tintColor = Nest.icon
        model.setImage(ChatIcon.boltSmall, for: .normal)
        model.contentHorizontalAlignment = .left
        model.titleLabel?.font = .systemFont(ofSize: 15, weight: .medium)
        model.titleLabel?.adjustsFontSizeToFitWidth = true
        model.titleLabel?.minimumScaleFactor = 0.8
        model.accessibilityIdentifier = "model"
        var style = UIButton.Configuration.plain()
        style.contentInsets = NSDirectionalEdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 26)
        style.image = ChatIcon.paperclip
        style.imagePadding = 6
        style.titleLineBreakMode = .byTruncatingTail
        style.baseForegroundColor = Nest.attachmentInk
        style.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var result = attributes
            result.font = .systemFont(ofSize: 15, weight: .medium)
            return result
        }
        preview.configuration = style
        preview.accessibilityHint = "轻点移除附件"
        closeQuote.tintColor = Nest.muted
        preview.addSubview(closeQuote)
        preview.contentHorizontalAlignment = .left
        preview.accessibilityIdentifier = "removeAttachment"
        preview.addAction(UIAction { [weak self] _ in self?.file = nil }, for: .touchUpInside)
        updateSubmitColors()
        submit.layer.cornerRadius = 16
        submit.addAction(
            UIAction { [weak self] _ in
                guard let self else { return }
                if !self.generating && self.editor.markedTextRange != nil { return }
                self.onSend?(self.draftText)
            }, for: .touchUpInside)
        [surface, hint, editor, partial, attachment, mic, submit, model, preview].forEach { addSubview($0) }
        let tap = UITapGestureRecognizer(target: self, action: #selector(focus))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        addGestureRecognizer(tap)
        refresh()
    }
    required init?(coder: NSCoder) { fatalError() }
    @objc func focus() { if recordingBar == nil { editor.becomeFirstResponder() } }
    func prepareImagePrompt() {
        guard recordingBar == nil, editor.markedTextRange == nil else { return }
        expanded = true
        let draft = draftText
        if draft.range(of: #"^/(画图|生图|image)(\s|[：:]|$)"#, options: [.regularExpression, .caseInsensitive]) == nil {
            populate("/画图 " + draft)
            onEdit?(draftText)
        }
        focus()
    }
    func appendDictation(_ text: String, focusAfter: Bool = true) {
        guard !text.isEmpty else { return }
        expanded = true
        populate(draftText + dictationSuffix(text))
        onEdit?(draftText)
        if focusAfter { focus() }
    }
    func reset(_ draft: String, quote: String? = nil) {
        resetting = true
        defer { resetting = false }
        editor.resignFirstResponder()
        file = nil
        expanded = !draft.isEmpty || quote != nil
        self.quote = quote
        populate(draft)
        refresh(animated: true)
    }
    func textViewDidBeginEditing(_ textView: UITextView) {
        hint.layer.removeAnimation(forKey: "centerPlaceholder")
        expanded = true
        refresh(animated: true)
        onFocus?()
    }
    func textViewDidEndEditing(_ textView: UITextView) {
        guard !resetting else { return }
        if textView.markedTextRange == nil { onEdit?(draftText) }
        expanded = hasContent || !textView.text.isEmpty
        let animate = !UIAccessibility.isReduceMotionEnabled && window != nil
        if animate && !expanded && recordingBar == nil {
            if let copy = model.snapshotView(afterScreenUpdates: false) {
                copy.frame = model.frame
                copy.autoresizingMask = [.flexibleTopMargin]
                copy.isUserInteractionEnabled = false
                copy.accessibilityElementsHidden = true
                addSubview(copy)
                UIView.animate(withDuration: 0.16, animations: { copy.alpha = 0 },
                               completion: { _ in copy.removeFromSuperview() })
            }
            if !generating {
                let slide = CABasicAnimation(keyPath: "transform.translation.x")
                slide.fromValue = hint.frame.minX + hint.intrinsicContentSize.width / 2 - bounds.midX
                slide.toValue = 0
                slide.duration = 0.31
                slide.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                hint.layer.add(slide, forKey: "centerPlaceholder")
            }
        }
        refresh(animated: animate)
    }
    func textViewDidChange(_ textView: UITextView) {
        guard !resetting else { return }
        if textView.markedTextRange == nil { onEdit?(draftText) }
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
        if !resetting && prefixLength > 0 && textView.markedTextRange == nil {
            let range = textView.selectedRange
            if range.length == 0 && range.location < prefixLength && prefixLength <= textView.attributedText.length {
                textView.selectedRange = NSRange(location: prefixLength, length: 0)
            }
            if range.length == 0 { textView.typingAttributes = typing }
        }
        submit.isEnabled = generating || textView.markedTextRange == nil
    }
    // Count wrapped fragments without mutating marked text, selection or the live TextKit stack.
    private func visualLineCount(width: CGFloat) -> CGFloat {
        guard showingText else { return 1 }
        let displayed = recordingBar == nil ? editor.attributedText : partial.attributedText
        guard let displayed, displayed.length > 0 else { return 1 }
        let text = NSTextStorage(attributedString: displayed)
        let layout = NSLayoutManager()
        let box = NSTextContainer(size: CGSize(width: width, height: .greatestFiniteMagnitude))
        box.lineFragmentPadding = 0
        layout.addTextContainer(box)
        text.addLayoutManager(layout)
        layout.ensureLayout(for: box)
        var lines: CGFloat = text.string.hasSuffix("\n") ? 1 : 0
        layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: box)) { _, _, _, _, stop in
            lines += 1
            if lines > 6 { stop.pointee = true }
        }
        return max(1, lines)
    }

    private func refresh(animated: Bool = false) {
        hint.text = generating ? (followUp ? "跟进" : "发送消息") : (hasConversation ? "发送消息" : "有问题，随便问")
        editor.accessibilityLabel = hint.text
        hint.textAlignment = (expanded || generating) ? .left : .center
        let recording = recordingBar != nil
        partial.isHidden = !recording || !showingText
        mic.isHidden = recording
        editor.alpha = recording ? 0 : 1
        hint.isHidden = !editor.text.isEmpty || recording || previewingImage
        model.isHidden = !expanded || recording
        let label = file?.name
        preview.isHidden = label == nil
        if preview.configuration?.title != label {
            preview.configuration?.title = label
            preview.accessibilityLabel = label
        }
        submit.isHidden = !hasAction || recording
        submit.isEnabled = generating || editor.markedTextRange == nil
        submit.accessibilityIdentifier = generating ? "stop" : "send"
        submit.accessibilityLabel = generating ? "停止生成" : "发送"
        submit.setImage(generating ? ChatIcon.stop : ChatIcon.send, for: .normal)
        let fill = expanded ? (editor.text.isEmpty ? Nest.expanded : Nest.typing) : Nest.bar
        let dark = traitCollection.userInterfaceStyle == .dark
        surface.contentView.backgroundColor = fill.withAlphaComponent(dark ? 0.98 : 0.87)
        surface.layer.borderWidth = dark ? 0.8 : 0
        surface.layer.borderColor = UIColor.white.withAlphaComponent(0.13).cgColor
        let width = max(1, bounds.width - 32)
        let rows = visualLineCount(width: width)
        let limit: CGFloat = (window?.bounds.height ?? 874) < 720 ? 4 : 6
        editor.isScrollEnabled = expanded && rows > limit
        let height = (showingText ? 92 + (min(limit, rows) - 1) * Nest.editorLine : Nest.compact) + fileHeight
        setNeedsLayout()
        if desired != height || previousInset != sideInset {
            previousInset = sideInset
            desired = height
            heightChanged?(height, animated)
        }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, h = bounds.height
        if previousWidth != w { previousWidth = w; refresh() }
        surface.frame = bounds
        surface.layer.cornerRadius = showingText ? 20 : 23
        recordingBar?.frame = CGRect(x: 0, y: h - 46, width: w, height: 46)
        let cy = h - 23
        let inset: CGFloat = expanded ? 16 : 46
        let textWidth = w - inset * 2 - (!expanded && hasAction ? 40 : 0)
        editor.frame = CGRect(
            x: inset, y: fileHeight + (expanded ? 14 : 12),
            width: max(1, textWidth), height: expanded ? max(23, h - fileHeight - 68) : 23)
        partial.frame = CGRect(x: 16, y: fileHeight + 14, width: max(1, w - 32), height: max(23, h - fileHeight - 68))
        hint.frame = editor.frame
        preview.frame = CGRect(x: 16, y: 4, width: max(1, w - 32), height: 30)
        closeQuote.frame = CGRect(x: preview.bounds.width - 20, y: 6, width: 18, height: 18)
        attachment.frame = CGRect(x: 1, y: cy - 22, width: 44, height: 44)
        rotatingGlyph.center = attachment.center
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
