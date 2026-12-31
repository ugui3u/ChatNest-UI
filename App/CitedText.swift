import SwiftUI
import UIKit

/// Keep links on the same baseline as the claim, including when the line wraps.
struct CitedText: View {
    let value: AttributedString
    var ask: ((String) -> Void)?
    @AppStorage("nest.siteIcons") private var icons = false
    @State private var loaded: [String: UIImage] = [:]

    var body: some View {
        let links = icons ? value.runs.compactMap { $0.link?.absoluteString } : []
        CitationLayout(value: value, loaded: icons ? loaded : [:], ask: ask).task(id: links) {
            for link in links {
                guard !Task.isCancelled else { return }
                guard let site = WebSite(link), site.mark == nil, loaded[site.name] == nil,
                    let url = site.iconURL
                else { continue }
                if let (data, _) = try? await URLSession.shared.data(from: url),
                    let image = UIImage(data: data), !Task.isCancelled
                {
                    loaded[site.name] = image
                }
            }
        }
    }
}

private enum ReplyUsageAction: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    var showReplyUsage: (() -> Void)? {
        get { self[ReplyUsageAction.self] }
        set { self[ReplyUsageAction.self] = newValue }
    }
}

struct CitationLayout: UIViewRepresentable {
    @Environment(\.showReplyUsage) private var showUsage
    let value: AttributedString
    @Environment(\.colorScheme) private var scheme
    let loaded: [String: UIImage]

    var ask: ((String) -> Void)?
    var chips = true
    var fontSize = Nest.body
    var heading = false
    var ink = Nest.ink
    var alignment: NSTextAlignment = .natural

    final class Coordinator: NSObject, UITextViewDelegate {
        var ask: ((String) -> Void)?
        var usage: (() -> Void)?
        var rendered: AttributedString?
        var traits: UITraitCollection?
        var alignment: NSTextAlignment?
        var heading: Bool?
        var images = [String: UIImage]()

        func textView(_ textView: UITextView, editMenuForTextIn range: NSRange,
                      suggestedActions: [UIMenuElement]) -> UIMenu? {
            guard let ask, range.length > 0, NSMaxRange(range) <= textView.attributedText.length else { return nil }
            let snippet = (textView.attributedText.string as NSString).substring(with: range)
                .replacingOccurrences(of: "\u{fffc}", with: "")
            guard !snippet.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            let quote = UIAction(title: "询问 ChatNest") { [weak textView] _ in
                textView?.selectedRange = NSRange(location: 0, length: 0)
                textView?.resignFirstResponder()
                DispatchQueue.main.async { ask(snippet) }
            }
            var items: [UIMenuElement] = [quote]
            if let usage {
                items.append(UIAction(title: "用量明细") { [weak textView] _ in
                    textView?.selectedRange = NSRange(location: 0, length: 0)
                    textView?.resignFirstResponder()
                    DispatchQueue.main.async { usage() }
                })
            }
            return UIMenu(children: items + suggestedActions)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView(usingTextLayoutManager: false)
        view.isEditable = false
        view.delegate = context.coordinator
        view.accessibilityIdentifier = "replyBody"
        view.isSelectable = true
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.textContainerInset = .zero
        view.textContainer.lineFragmentPadding = 0
        view.adjustsFontForContentSizeCategory = false
        view.linkTextAttributes = [:]
        return view
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width else { return nil }
        let size = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: ceil(size.height) + 1)
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let state = context.coordinator
        state.ask = ask
        state.usage = showUsage
        let traits = UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)
        // Rendering another token elsewhere must not collapse a selection in this reply.
        if state.rendered == value, state.traits == traits, state.images == loaded,
           state.alignment == alignment, state.heading == heading { return }
        state.alignment = alignment
        state.heading = heading
        state.rendered = value
        state.traits = traits
        state.images = loaded
        let result = NSMutableAttributedString()
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        style.minimumLineHeight = max(Nest.leading, UIFont.systemFont(ofSize: fontSize).lineHeight)
        var lastURL: URL?
        for run in value.runs {
            if chips, let link = run.link, let site = WebSite(link.absoluteString) {
                if lastURL != link {
                    let chip = NSTextAttachment()
                    chip.image = pill(site, traits)
                    chip.bounds = CGRect(origin: CGPoint(x: 0, y: -4), size: chip.image!.size)
                    let part = NSMutableAttributedString(attachment: chip)
                    part.addAttributes([.link: link, .paragraphStyle: style], range: NSRange(location: 0, length: 1))
                    result.append(part)
                }
                lastURL = link
            } else {
                lastURL = nil
                let intent = run.inlinePresentationIntent
                let weight: UIFont.Weight = heading || intent?.contains(.stronglyEmphasized) == true ? .semibold : .regular
                var font = intent?.contains(.code) == true
                    ? UIFont.monospacedSystemFont(ofSize: fontSize, weight: weight)
                    : UIFont.systemFont(ofSize: fontSize, weight: weight)
                if intent?.contains(.emphasized) == true,
                   let descriptor = font.fontDescriptor.withSymbolicTraits(font.fontDescriptor.symbolicTraits.union(.traitItalic)) {
                    font = UIFont(descriptor: descriptor, size: fontSize)
                }
                var attributes: [NSAttributedString.Key: Any] = [
                    .font: font, .foregroundColor: ink, .paragraphStyle: style
                ]
                if let link = run.link {
                    attributes[.link] = link
                    attributes[.foregroundColor] = Nest.accent
                }
                if intent?.contains(.strikethrough) == true { attributes[.strikethroughStyle] = 1 }
                result.append(NSAttributedString(string: String(value[run.range].characters), attributes: attributes))
            }
        }
        view.attributedText = result
    }

    private func pill(_ site: WebSite, _ traits: UITraitCollection) -> UIImage {
        let label = String(site.name.prefix(29)) + (site.name.count > 29 ? "…" : "")
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 9.5),
            .foregroundColor: Nest.muted.resolvedColor(with: traits),
        ]
        let size = CGSize(width: ceil((label as NSString).size(withAttributes: attrs).width) + 29, height: 19)
        return UIGraphicsImageRenderer(size: size).image { _ in
            Nest.pair(0xf0f0f0, 0x262626).resolvedColor(with: traits).setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 9.5).fill()
            if let image = site.mark ?? loaded[site.name] {
                image.draw(in: CGRect(x: 5, y: 4, width: 11, height: 11))
            } else {
                site.color.setFill()
                UIBezierPath(ovalIn: CGRect(x: 5, y: 4, width: 11, height: 11)).fill()
                let mark = String(site.name.prefix(1)).uppercased() as NSString
                mark.draw(
                    at: CGPoint(x: 7.5, y: 4.8),
                    withAttributes: [.foregroundColor: UIColor.white, .font: UIFont.boldSystemFont(ofSize: 8)])
            }
            (label as NSString).draw(at: CGPoint(x: 19, y: 3.7), withAttributes: attrs)
        }
    }
}
