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
    static let bubble = pair(0xecf7ff, 0x003956)
    static let bubbleInk = pair(0x265b83, 0xd5eeff)
    static let accent = pair(0x49a2f7, 0x039cff)
    static let bar = pair(0xfdfdfd, 0x131313)
    static let expanded = pair(0xfdfdfd, 0x282828)
    static let placeholder = pair(0x8d8d8d, 0x737373)
    static let tabIcon = pair(0x7f7e7f, 0x888888)
    static let typing = pair(0xfdfdfd, 0x111111)
    static let selected = pair(0xe8e8e8, 0x4e4e4e)
    static let nav = pair(0xf9f9f9, 0x181818)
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
        gradient.colors = (top ? [1.0, 0.93, 0.0] : [0.0, 0.94, 1.0]).map {
            color.withAlphaComponent(CGFloat($0)).cgColor
        }
        gradient.locations = top ? [0, 0.44, 1] : [0, 0.6, 1]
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
    static func glass(_ surface: UIVisualEffectView) {
        surface.isUserInteractionEnabled = true
        surface.clipsToBounds = true
        surface.layer.cornerRadius = Nest.radius
        surface.layer.borderWidth = 0.75
        surface.layer.borderColor = UIColor.white.withAlphaComponent(0.12).cgColor
        surface.contentView.backgroundColor = Nest.pair(0xfdfdfd, 0x272727).withAlphaComponent(0.83)
    }
}
