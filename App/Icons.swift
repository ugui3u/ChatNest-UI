import UIKit

// SDK artwork is stored as template SVGs. Draw only the shapes that differ in the iOS references.
@MainActor
enum ChatIcon {
    static let homeOutline = UIImage(resource: .sdkHome)
    static let incognito = UIImage(resource: .sdkPrivacyIntern)
    static let attachment = UIImage(resource: .sdkPlusLg)
    static let jump = UIImage(resource: .sdkArrowDown)
    static let send = UIImage(resource: .sdkArrowUp)
    static let stop = UIImage(resource: .sdkStopSm)
    static let search = UIImage(resource: .sdkSearch)
    static let compose = UIImage(resource: .sdkPencilSquare)
    static let chevron = UIImage(resource: .sdkChevronRight)
    static let copy = UIImage(resource: .sdkCopy)
    static let feedback = UIImage(resource: .sdkThumbs)
    static let ellipsis = UIImage(resource: .sdkDotsHorizontal)
    static let menu = UIImage(resource: .sdkSidebarMenuMobile)
    static let liked = UIImage(resource: .sdkThumbUpFilled)
    static let disliked = UIImage(resource: .sdkThumbDownFilled)
    static let copied = UIImage(resource: .sdkCheck)

    static let pin = UIImage(resource: .sdkPin)
    static let unpin = UIImage(resource: .sdkUnpin)
    static let rename = UIImage(resource: .sdkPencil)
    static let lock = UIImage(resource: .sdkLockKeyHole)
    static let archive = UIImage(resource: .sdkArchive)
    static let unarchive = UIImage(resource: .sdkUnarchive)
    static let trash = UIImage(resource: .sdkTrashRemove)
    static let menuCopy = draw(21) { _ in
        copy.draw(in: CGRect(x: 0, y: 0, width: 21, height: 21))
    }
    static let selectText = draw(21, weight: 1.7) { c in
        c.start(3, 3); c.line(3, 16); c.quad(3, 18, 5, 18); c.line(12, 18)
        c.start(9, 3); c.line(16, 3); c.quad(18, 3, 18, 5); c.line(18, 18)
        c.start(7, 8.5); c.line(14, 8.5)
        c.start(7, 12); c.line(11, 12)
        c.strokePath()
        c.fillEllipse(in: CGRect(x: 1, y: 1, width: 4, height: 4))
        c.fillEllipse(in: CGRect(x: 16, y: 16, width: 4, height: 4))
    }
    static let menuShare = UIImage(resource: .sdkShare)
    static let replyBranch = draw(22, weight: 1.85) { c in
        c.start(2.8, 11); c.line(8, 11)
        c.quad(9.4, 11, 10.4, 10); c.line(17.5, 3.9)
        c.start(12.9, 3.9); c.line(17.5, 3.9); c.line(17.5, 8.4)
        c.start(11.9, 13); c.line(17.5, 18.1)
        c.start(12.9, 18.1); c.line(17.5, 18.1); c.line(17.5, 13.6)
        c.strokePath()
    }
    static let replyRetry = draw(22, weight: 1.85) { c in
        for _ in 0..<2 {
            c.start(2.9, 10.1)
            c.curve(3.6, 2.8, 12.9, 0.1, 17.9, 6.5)
            c.start(13.6, 6.5); c.line(18.1, 6.5); c.line(18.1, 2.9)
            c.strokePath()
            c.translateBy(x: 22, y: 22)
            c.scaleBy(x: -1, y: -1)
        }
    }
    static let replyWeb = draw(22, weight: 1.8) { c in
        c.ring(11, 11, 8.25)
        c.strokeEllipse(in: CGRect(x: 7.8, y: 2.75, width: 6.4, height: 16.5))
        c.start(2.75, 11); c.line(19.25, 11); c.strokePath()
    }
    static let info = UIImage(resource: .sdkInfo)
    static let camera = UIImage(resource: .sdkCamera)
    static let photo = UIImage(resource: .sdkImageSquare)
    static let paperclip = UIImage(resource: .sdkPaperclip)
    static let plugin = UIImage(resource: .sdkAtSign)

    private static func draw(
        _ side: CGFloat = 24, weight: CGFloat = 2, scale: CGFloat = 1,
        _ paint: (CGContext) -> Void
    ) -> UIImage {
        let size = CGSize(width: side * scale, height: side * scale)
        return UIGraphicsImageRenderer(size: size).image { renderer in
            let c = renderer.cgContext
            c.scaleBy(x: scale, y: scale)
            c.setLineWidth(weight)
            c.setLineJoin(.round)
            c.setLineCap(.round)
            c.setFillColor(UIColor.black.cgColor)
            c.setStrokeColor(UIColor.black.cgColor)
            paint(c)
        }.withRenderingMode(.alwaysTemplate)
    }

    static let home = draw { c in
        let door: CGFloat = 3.25
        c.start(3.65, 17.75)
        c.line(3.65, 11)
        c.quad(3.65, 9.45, 4.9, 8.45)
        c.line(10, 4.55)
        c.quad(12, 3.05, 14, 4.55)
        c.line(19.1, 8.45)
        c.quad(20.35, 9.45, 20.35, 11)
        c.line(20.35, 17.75)
        c.quad(20.35, 20, 18.1, 20)
        c.line(12 + door, 20)
        c.line(12 + door, 17)
        c.addArc(center: CGPoint(x: 12, y: 17), radius: door, startAngle: 0, endAngle: -.pi, clockwise: true)
        c.line(12 - door, 20)
        c.line(5.9, 20)
        c.quad(3.65, 20, 3.65, 17.75)
        c.closePath()
        c.drawPath(using: .fillStroke)
    }
    private static func kernel(_ scale: CGFloat, filled: Bool = false) -> UIImage {
        draw(scale: scale) { c in
            // Six soft lobes with a slightly tilted pair of smiling eyes.
            c.start(6, 6.1)
            c.curve(6.8, 2.6, 10.8, 1.4, 13.65, 4.05)
            c.curve(17.3, 3.05, 20.65, 5.7, 19.85, 9.65)
            c.curve(22.7, 12.25, 21.5, 16.55, 17.7, 17.55)
            c.curve(16.8, 21.2, 12.8, 22.4, 9.8, 19.75)
            c.curve(6, 20.6, 3, 17.8, 3.85, 14)
            c.curve(1.1, 11.3, 2.2, 7.1, 6, 6.1)
            c.closePath()
            if filled {
                c.drawPath(using: .fillStroke)
                c.setBlendMode(.clear)
            }
            c.start(6.85, 11.3)
            c.quad(8.05, 9.45, 10.05, 10.7)
            c.start(13.2, 9.8)
            c.quad(14.5, 7.95, 16.4, 9.1)
            c.strokePath()
        }
    }
    private static func grid(_ scale: CGFloat) -> UIImage {
        draw(scale: scale) { c in
            for x: CGFloat in [6.85, 16.85] {
                for y: CGFloat in [6.85, 16.85] { c.ring(x, y, 3.15) }
            }
        }
    }
    static let faceFilled = kernel(1, filled: true)
    static let moreFilled = draw { c in
        for x: CGFloat in [7, 17] {
            for y: CGFloat in [7, 17] {
                c.fillEllipse(in: CGRect(x: x - 4, y: y - 4, width: 8, height: 8))
            }
        }
    }
    static let face = kernel(1)
    static let faceLarge = kernel(28 / 24)
    static let more = grid(1)
    static let moreLarge = grid(28 / 24)

    static let mic = draw { c in
        c.roundRect(8, 2.4, 8, 12.3, 4)
        c.start(4.6, 13.8)
        c.curve(7.2, 20.35, 16.8, 20.35, 19.4, 13.8)
        c.start(12, 18.8); c.line(12, 22)
        c.strokePath()
    }
    static let settings = draw { c in
        // Repeat a rounded tooth every sixth of a turn.
        c.translateBy(x: 12, y: 12)
        c.start(-2.05, -9.65)
        for _ in 0..<6 {
            c.quad(-1.75, -10.15, -1.05, -10.15)
            c.line(1.05, -10.15)
            c.quad(1.75, -10.15, 2.05, -9.65)
            c.line(3.38, -7.3)
            c.quad(3.8, -6.6, 4.5, -6.6)
            c.rotate(by: .pi / 3)
            c.line(-2.05, -9.65)
        }
        c.closePath()
        c.strokePath()
        c.ring(0, 0, 3.5)
    }
    private static func lightning(_ scale: CGFloat) -> UIImage {
        draw(weight: 2.8, scale: scale) { c in
            c.start(14, 3.25); c.line(4.4, 14.5); c.line(11.8, 14.5)
            c.line(9.9, 20.75); c.line(19.6, 9.5); c.line(12.2, 9.5)
            c.closePath(); c.drawPath(using: .fillStroke)
        }
    }
    static let bolt = lightning(1)
    static let boltSmall = lightning(0.625)
    static let reset = draw { c in
        c.start(3.5, 4.8); c.line(3.5, 9.35); c.line(7.4, 9.35)
        c.start(3.5, 9.35)
        c.addArc(
            center: CGPoint(x: 12, y: 12), radius: 8.6, startAngle: -.pi * 0.9, endAngle: .pi * 0.94, clockwise: false)
        c.strokePath()
    }
    static let speaker = draw(20, weight: 1.5) { c in
        c.start(2, 8); c.quad(2, 6.6, 3.3, 6.6); c.line(5.4, 6.6)
        c.line(8.7, 4.05); c.quad(10, 3.05, 10, 4.65)
        c.line(10, 15.3); c.quad(10, 16.9, 8.7, 15.9); c.line(5.4, 13.4)
        c.line(3.3, 13.4); c.quad(2, 13.4, 2, 12); c.closePath()
        c.start(13, 7.1); c.quad(15.2, 10, 13, 12.9)
        c.start(16.25, 6.3); c.quad(19.15, 10, 16.25, 13.7)
        c.strokePath()
    }
    static let share = draw(20, weight: 1.5) { c in
        c.start(4, 10.8); c.line(4, 14); c.quad(4, 16, 6, 16)
        c.line(14, 16); c.quad(16, 16, 16, 14); c.line(16, 10.8)
        c.start(10, 11.6); c.line(10, 4.4)
        c.start(6.9, 7.1); c.line(9.5, 4.5); c.quad(10, 4, 10.5, 4.5); c.line(13.1, 7.1)
        c.strokePath()
    }
    static let quote = draw(16, weight: 2) { c in
        c.start(4.5, 12.5)
        c.line(6, 12.5); c.line(8, 14.35); c.line(10, 12.5); c.line(12, 12.5)
        c.quad(14.5, 12.5, 14.5, 10); c.line(14.5, 4); c.quad(14.5, 1.5, 12, 1.5)
        c.line(4, 1.5); c.quad(1.5, 1.5, 1.5, 4); c.line(1.5, 10)
        c.quad(1.5, 12.5, 4.5, 12.5)
        c.start(5.5, 5.5); c.line(10.5, 5.5); c.start(5.5, 8.5); c.line(8, 8.5); c.strokePath()
    }
}

private extension CGContext {
    func start(_ x: CGFloat, _ y: CGFloat) { move(to: CGPoint(x: x, y: y)) }
    func line(_ x: CGFloat, _ y: CGFloat) { addLine(to: CGPoint(x: x, y: y)) }
    func quad(_ x: CGFloat, _ y: CGFloat, _ u: CGFloat, _ v: CGFloat) {
        addQuadCurve(to: CGPoint(x: u, y: v), control: CGPoint(x: x, y: y))
    }
    func curve(_ x: CGFloat, _ y: CGFloat, _ u: CGFloat, _ v: CGFloat, _ a: CGFloat, _ b: CGFloat) {
        addCurve(to: CGPoint(x: a, y: b), control1: CGPoint(x: x, y: y), control2: CGPoint(x: u, y: v))
    }
    func ring(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        strokeEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }
    func roundRect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) {
        addPath(
            CGPath(
                roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerWidth: r, cornerHeight: r, transform: nil))
        strokePath()
    }
}
