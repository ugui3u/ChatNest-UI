import UIKit
import SwiftUI

enum Nest {
    static let margin: CGFloat = 20
    static let body: CGFloat = 17
    static let leading: CGFloat = 25.67
    static let paragraph: CGFloat = 24
    static let bubbleRadius: CGFloat = 20
    static let compact: CGFloat = 46
    static let keyboardGap: CGFloat = 12
    static let restingGap: CGFloat = 48
    static let editorLine: CGFloat = 24
    static let radius: CGFloat = 22
    static let motion = 0.34
    static func pair(_ light: Int, _ dark: Int) -> UIColor {
        UIColor { traits in
            let n = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                displayP3Red: CGFloat(n >> 16) / 255,
                green: CGFloat((n >> 8) & 255) / 255,
                blue: CGFloat(n & 255) / 255, alpha: 1)
        }
    }
    static let canvas = pair(0xfcfcfc, 0)
    static let ink = pair(0x111111, 0xf5f5f5)
    static let icon = pair(0x0d0d0d, 0xffffff)
    static let muted = pair(0x5d5d5d, 0xaaaaaa)
    static let attachmentInk = pair(0x265b83, 0xd5eeff)
    static let accent = pair(0x49a2f7, 0x039cff)
    static let bar = pair(0xfdfdfd, 0x131313)
    static let expanded = pair(0xfdfdfd, 0x282828)
    static let placeholder = pair(0x8d8d8d, 0x737373)
    static let tabIcon = pair(0x7f7e7f, 0x888888)
    static let selected = pair(0xe8e8e8, 0x494949)
    static let nav = pair(0xf9f9f9, 0x181818)
}

/// The chat palette is local to this device and independent of the interface style.
struct ChatAccent: Identifiable, Hashable {
    let id: String
    let name: String
    let swatch: UIColor
    let bubble: UIColor
    let bubbleInk: UIColor
    let send: UIColor
    let create: UIColor
    let buttonInk: UIColor

    static let black = ChatAccent(
        id: "black", name: "黑色", swatch: Nest.pair(0x0d0d0d, 0xf2f2f2),
        bubble: Nest.pair(0xf2f2f2, 0x414141), bubbleInk: Nest.pair(0x0d0d0d, 0xffffff),
        send: Nest.pair(0x000000, 0xffffff), create: Nest.pair(0x191919, 0xf2f2f2),
        buttonInk: Nest.pair(0xffffff, 0x0d0d0d))

    private static func color(
        _ id: String, _ name: String, _ rgb: Int, _ light: Int, _ dark: Int, darkIcon: Bool = false
    ) -> ChatAccent {
        // The picker samples are sRGB. The bubbles use lighter and darker tints for legibility.
        let fill = UIColor(red: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        return ChatAccent(id: id, name: name, swatch: fill, bubble: Nest.pair(light, dark),
                          bubbleInk: Nest.ink, send: fill, create: fill,
                          buttonInk: darkIcon ? UIColor(white: 0.05, alpha: 1) : .white)
    }

    static let choices: [ChatAccent] = [
        color("blue", "蓝色", 0x2a7ffd, 0xe7f1ff, 0x173b68),
        color("cyan", "青色", 0x00a5fe, 0xe3f5ff, 0x003956, darkIcon: true),
        color("green", "绿色", 0x00b42d, 0xe4f7e8, 0x103e26, darkIcon: true),
        color("lime", "青柠绿", 0xb5d60a, 0xf1f7d6, 0x364514, darkIcon: true),
        color("yellow", "黄色", 0xffc300, 0xfff4ce, 0x503c09, darkIcon: true),
        color("orange", "橙色", 0xfe6400, 0xffeddf, 0x592d15, darkIcon: true),
        color("pink", "粉色", 0xfe17ae, 0xffe8f5, 0x581638, darkIcon: true),
        color("magenta", "洋红色", 0xe534e6, 0xfce8fc, 0x501c51, darkIcon: true),
        color("purple", "紫色", 0xa155fd, 0xf2e9ff, 0x38215e),
        .black,
    ]
}

extension View {
    func chatSendButton(_ accent: ChatAccent) -> some View {
        foregroundStyle(Color(uiColor: accent.buttonInk)).frame(width: 32, height: 32)
            .background(Color(uiColor: accent.send), in: Circle())
            .frame(width: 46, height: 46).contentShape(Rectangle())
    }
}

extension UIView {
    func floating(_ radius: CGFloat, strength: Float = 0.09) {
        layer.cornerRadius = radius
        layer.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowRadius = 18
        layer.shadowOffset = CGSize(width: 0, height: 4)
        layer.shadowOpacity = strength
    }
}

@MainActor
func symbol(_ image: UIImage, _ label: String, _ id: String) -> UIButton {
    let b = UIButton(type: .system)
    b.setImage(image, for: .normal)
    b.tintColor = Nest.icon
    b.accessibilityLabel = label
    b.accessibilityIdentifier = id
    return b
}

final class Fade: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    private let top: Bool
    init(top: Bool) {
        self.top = top
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        update()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (self: Fade, _: UITraitCollection) in self.update()
        }
    }
    required init?(coder: NSCoder) { fatalError() }
    private func update() {
        let gradient = layer as! CAGradientLayer
        let color = (top ? Nest.nav : Nest.canvas).resolvedColor(with: traitCollection)
        gradient.colors = (top ? [0.82, 0.76, 0.48, 0.0] : [0.0, 0.24, 0.78, 1.0]).map {
            color.withAlphaComponent(CGFloat($0)).cgColor
        }
        gradient.locations = top ? [0, 0.38, 0.69, 1] : [0, 0.25, 0.44, 0.55]
    }
}

@MainActor
enum NavigationInk {
    static let voice = stroke([(1, 6.5, 1, 11.5), (6, 1, 6, 17), (11, 3.5, 11, 13.5), (16, 7, 16, 11)])
    private static func stroke(_ lines: [(CGFloat, CGFloat, CGFloat, CGFloat)]) -> UIImage {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 18, height: 18)).image { renderer in
            let context = renderer.cgContext
            context.setStrokeColor(UIColor.black.cgColor)
            context.setLineWidth(2)
            context.setLineCap(.round)
            for (x, y, u, v) in lines {
                context.move(to: CGPoint(x: x, y: y))
                context.addLine(to: CGPoint(x: u, y: v))
            }
            context.strokePath()
        }
        return image.withRenderingMode(.alwaysTemplate)
    }
    static func glass(radius: CGFloat) -> UIVisualEffectView {
        let surface: UIVisualEffectView
        if #available(iOS 26.0, *) {
            surface = UIVisualEffectView(effect: UIGlassEffect(style: .regular))
        } else {
            surface = UIVisualEffectView(effect: UIBlurEffect(style: .systemUltraThinMaterial))
            surface.clipsToBounds = true
            surface.contentView.backgroundColor = Nest.bar.withAlphaComponent(0.32)
            surface.layer.borderWidth = 0.6
            surface.layer.borderColor = UIColor.white.withAlphaComponent(0.4).cgColor
        }
        surface.layer.cornerCurve = .continuous
        setRadius(radius, on: surface)
        return surface
    }

    static func setRadius(_ radius: CGFloat, on surface: UIVisualEffectView) {
        if #available(iOS 26.0, *) {
            surface.cornerConfiguration = .uniformCorners(radius: .fixed(radius))
        } else {
            surface.layer.cornerRadius = radius
        }
    }
}
