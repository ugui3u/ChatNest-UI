#if !SWIFT_PACKAGE
    import Testing
    import UIKit
    @testable import ChatNest

    @MainActor
    struct ComposerTests {
        private func makeComposer() -> Composer {
            let bar = Composer(frame: CGRect(x: 0, y: 0, width: 378, height: Nest.compact))
            bar.heightChanged = { [weak bar] height, _ in bar?.frame.size.height = height }
            bar.layoutIfNeeded()
            return bar
        }

        @Test func replyQuotesUseRenderedText() {
            let text = ReplyExcerpt.plain(
                "## **（内容）**\n\n> [链接](https://example.org) 和 *强调*\n- `a**b`\n```swift\n**raw**\n```")
            #expect(text == "（内容） 链接 和 强调 a**b **raw**")
            let bar = makeComposer()
            bar.reset("草稿", quote: text)
            #expect(bar.preview.accessibilityLabel == text)
            #expect(bar.preview.configuration?.title == text)
        }

        @Test func searchIncludesBodyAndKeepsChatScope() {
            var archived = ThreadRecord(title: "已收起", messages: [Message(.user, "nova")])
            archived.archived = true
            let pinned = ThreadRecord(title: "名为 Nova", messages: [Message(.user, "你好")], pinned: true)
            let item = ThreadRecord(title: "示例", messages: [Message(.assistant, "**Nova** 文本")])
            let threads = [archived, pinned, item]
            let catalog = SearchCatalog(threads: threads, opened: [item.id], archived: false)
            #expect(catalog.recent.first?.id == item.id)
            #expect(catalog.recent.first?.preview(for: "nova") == "Nova 文本")
            #expect(catalog.results("nova", category: .chats, pinnedOnly: false).map(\.id) == [pinned.id, item.id])
            #expect(catalog.results("nova", category: .all, pinnedOnly: true).map(\.id) == [pinned.id])
            #expect(catalog.results("Orion", category: .pages, pinnedOnly: false).count == 1)
            let archive = SearchCatalog(threads: threads, opened: [], archived: true)
            #expect(archive.entries.map(\.id) == [archived.id])
        }

        @Test func multilineDraftShrinksAfterDeletion() {
            let bar = makeComposer()
            let draft = Array(repeating: "中文🌙", count: 8).joined(separator: "\n")
            bar.reset(draft)
            bar.layoutIfNeeded()
            #expect(bar.editor.text == draft)
            #expect(bar.editor.isScrollEnabled)
            #expect(bar.bounds.height == 92 + 5 * Nest.editorLine)
            bar.editor.selectedRange = NSRange(location: draft.utf16.count, length: 0)
            bar.editor.contentOffset = .zero
            bar.revealCaret()
            let caret = bar.editor.caretRect(for: bar.editor.endOfDocument)
            #expect(caret.maxY <= bar.editor.bounds.maxY + 1)
            #expect(caret.minY >= bar.editor.bounds.minY - 1)
            bar.editor.text = "一行"
            bar.textViewDidChange(bar.editor)
            bar.layoutIfNeeded()
            #expect(!bar.editor.isScrollEnabled)
            #expect(bar.bounds.height == 92)
            #expect(!bar.submit.isHidden)
            bar.editor.text = " \n"
            bar.textViewDidChange(bar.editor)
            #expect(bar.submit.isHidden)
            #expect(bar.bounds.height == 92 + Nest.editorLine)
        }

        @Test func quoteAndKeyboardDismissalPreserveDraft() {
            let bar = makeComposer()
            var edits: [String] = []
            bar.onEdit = { edits.append($0) }
            bar.reset("待发送", quote: "引用")
            #expect(edits.isEmpty)
            #expect(!bar.preview.isHidden)
            #expect(bar.bounds.height == 124)
            bar.textViewDidEndEditing(bar.editor)
            #expect(edits == ["待发送"])
            #expect(bar.expanded)
            bar.reset("")
            #expect(bar.preview.isHidden)
            #expect(bar.bounds.height == Nest.compact)
            #expect(edits.count == 1)
        }

        @Test func modelAndActionIconsInNarrowComposer() {
            let bar = makeComposer()
            bar.frame.size.width = 296
            bar.reset("草稿")
            bar.layoutIfNeeded()
            #expect(!bar.model.isHidden && !bar.submit.isHidden)
            #expect(bar.attachment.frame.maxX <= bar.model.frame.minX)
            #expect(bar.model.frame.maxX <= bar.mic.frame.minX)
            #expect(bar.mic.frame.maxX <= bar.submit.frame.minX)
            #expect(bar.submit.accessibilityLabel == "发送")
            #expect(bar.submit.currentImage?.size == ChatIcon.send.size)
            bar.generating = true
            #expect(bar.submit.accessibilityLabel == "停止生成")
            #expect(bar.submit.currentImage?.size == ChatIcon.stop.size)
        }

        @Test func mixedScriptWrapPreservesSelection() {
            let bar = makeComposer()
            let draft = String(repeating: "今晚 🌌 Swift ", count: 10)
            bar.reset(draft)
            let selection = NSRange(location: 3, length: 2)
            bar.editor.selectedRange = selection
            bar.textViewDidChange(bar.editor)
            bar.layoutIfNeeded()
            #expect(bar.bounds.height > 92)
            #expect(bar.editor.selectedRange == selection)
            #expect(bar.editor.text == draft)
        }
    }
#endif
