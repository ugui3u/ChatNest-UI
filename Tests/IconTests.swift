#if !SWIFT_PACKAGE
    import Testing
    import UIKit
    @testable import ChatNest

    @MainActor
    struct IconTests {
        @Test func sdkIconsRenderAsNonemptyTemplates() {
            let groups: [(CGFloat, [UIImage])] = [
                (18, [ChatIcon.copy, ChatIcon.feedback, ChatIcon.copied, ChatIcon.liked, ChatIcon.disliked]),
                (20, [ChatIcon.chevron]),
                (
                    22,
                    [
                        ChatIcon.pin, ChatIcon.unpin, ChatIcon.rename, ChatIcon.lock, ChatIcon.archive,
                        ChatIcon.unarchive, ChatIcon.trash, ChatIcon.menuShare, ChatIcon.info,
                    ]
                ),
                (
                    24,
                    [
                        ChatIcon.menu, ChatIcon.attachment, ChatIcon.incognito, ChatIcon.send, ChatIcon.stop,
                        ChatIcon.search, ChatIcon.compose, ChatIcon.camera, ChatIcon.photo, ChatIcon.paperclip,
                        ChatIcon.plugin, UIImage(resource: .sdkChat), UIImage(resource: .sdkFileDocument),
                        UIImage(resource: .sdkXCircleFilledCrossedClose),
                    ]
                ),
                (26, [ChatIcon.jump]),
                (28, [ChatIcon.homeOutline, ChatIcon.ellipsis]),
            ]
            for (side, icons) in groups {
                for image in icons {
                    #expect(image.size == CGSize(width: side, height: side))
                    #expect(image.renderingMode == .alwaysTemplate)
                    // Check the template against a black background, including icons that appear only after tapping.
                    let rect = CGRect(x: 0, y: 0, width: 64, height: 64)
                    var alpha = [UInt8](repeating: 0, count: 64 * 64)
                    alpha.withUnsafeMutableBytes { bytes in
                        let context = CGContext(
                            data: bytes.baseAddress, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 64,
                            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
                        UIGraphicsPushContext(context)
                        image.withTintColor(.white, renderingMode: .alwaysOriginal).draw(in: rect)
                        UIGraphicsPopContext()
                    }
                    #expect(alpha.contains { $0 > 128 })
                    #expect(alpha.contains(0))
                }
            }
        }
    }
#endif
