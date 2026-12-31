#if !SWIFT_PACKAGE
    import Testing
    import UIKit
    @testable import ChatNest

    @MainActor
    struct WorkspaceTests {
        @Test func pinsOrderAndAppearanceSurviveButMessagesDoNot() throws {
            let key = "ChatNest.Tests." + UUID().uuidString
            let defaults = try #require(UserDefaults(suiteName: key))
            defer { defaults.removePersistentDomain(forName: key) }
            let model = Workspace(defaults: defaults)
            model.name = "Cloud"
            model.pinned = .images
            model.order.swapAt(0, 2)
            model.animated = false
            model.theme = 2
            model.modern = false
            model.draft = "Private draft"
            model.messages = []
            let next = Workspace(defaults: defaults)
            #expect(next.name == "Cloud")
            #expect(next.pinned == .images)
            #expect(next.order == model.order)
            #expect(!next.animated && !next.modern && next.theme == 2)
            #expect(next.draft.isEmpty && !next.messages.isEmpty)
            next.pinned = nil
            #expect(Workspace(defaults: defaults).pinned == nil)
        }

        @Test func toolFilteringAndArtwork() {
            let model = Workspace(defaults: nil)
            model.query = " CoD "
            #expect(model.matches == [.codex])
            model.query = "项目"
            #expect(model.matches == [.projects])
            model.query = ""
            #expect(model.matches.count == 10)
            #expect(Array(model.matches.suffix(2)) == [.sites, .usage])
            model.query = "用量"
            #expect(model.matches == [.usage])
            for card in model.order {
                #expect(card.icon.size == CGSize(width: 28, height: 28))
                #expect(card.icon.renderingMode == .alwaysOriginal)
            }
        }

        @Test func attachmentOnlyAndPendingResponse() throws {
            let model = Workspace(defaults: nil)
            let count = model.messages.count
            model.draft = " "
            model.send()
            #expect(model.messages.count == count)
            model.pending = KernelAttachment(title: "stars.txt")
            model.send()
            let sent = try #require(model.messages.last)
            #expect(model.sentAttachments[sent.id]?.title == "stars.txt")
            #expect(model.pending == nil && model.thinking)
            model.draft = "下一条"
            model.send()
            #expect(model.messages.count == count + 1 && model.draft == "下一条")
        }

        @Test func imagePreviewIsBounded() async throws {
            let image = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 600)).image { context in
                UIColor.blue.setFill()
                context.fill(CGRect(x: 0, y: 0, width: 900, height: 600))
            }
            let data = try #require(image.pngData())
            let result = await KernelAttachment.thumbnail(data)
            #expect(result?.size.width == 640)
            #expect(await KernelAttachment.thumbnail(Data()) == nil)
        }
    }
#endif
