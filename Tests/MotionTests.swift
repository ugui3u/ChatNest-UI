import Testing
#if SWIFT_PACKAGE
    @testable import NestLogic
#else
    @testable import ChatNest
#endif

struct MotionTests {
    @Test func pendingDelimitersDoNotFlashInStreamingMarkdown() {
        #expect(Block.parse("标题\n\n### ", streaming: true) == [.paragraph("标题")])
        #expect(Block.parse("### 观星\n- ", streaming: true) == [.title(3, "观星")])
        #expect(Block.parse("1.", streaming: true).isEmpty)
        #expect(Block.parse("1.") == [.paragraph("1.")])
        #expect(Block.parse("```swift\n#", streaming: true) == [.code("swift", "#")])
        #expect(Block.streamingInline("**") == "")
        #expect(Block.streamingInline("**星") == "**星**")
        #expect(Block.streamingInline("**星空*") == "**星空**")
        #expect(Block.streamingInline("**星空**") == "**星空**")
        #expect(Block.streamingInline("先看 *北") == "先看 *北*")
        #expect(Block.streamingInline("用 `Swift") == "用 `Swift`")
        #expect(Block.streamingInline("2 * 3") == "2 * 3")
    }

    @Test func onlyNewTextFadesIn() {
        var trail = RevealTrail()
        trail.update(to: 8, at: 0, streaming: false)
        #expect(trail.batches.isEmpty)
        trail.update(to: 10, at: 1, streaming: true)
        trail.update(to: 14, at: 1.2, streaming: true)
        #expect(trail.batches.map(\.range) == [8..<10, 10..<14])
        #expect(trail.batches.map(\.start) == [1, 1.2])
        trail.update(to: 14, at: 1.48, streaming: true)
        #expect(trail.batches.map(\.range) == [10..<14])
        trail.update(to: 14, at: 1.7, streaming: false)
        #expect(trail.batches.isEmpty)
    }

    @Test func markdownClosingAndMotionCurve() {
        var trail = RevealTrail()
        trail.update(to: 6, at: 0, streaming: true)
        trail.update(to: 8, at: 0.1, streaming: true)
        trail.update(to: 5, at: 0.2, streaming: true)
        #expect(trail.batches.map(\.range) == [0..<5])
        #expect(trail.batches.first?.start == 0)
        #expect(RevealTrail.opacity(age: -1) == 0)
        #expect(RevealTrail.opacity(age: 0.1) < RevealTrail.opacity(age: 0.3))
        #expect(RevealTrail.opacity(age: 0.5) == 1)
    }

    @Test @MainActor func archiveAndDeleteKeepDraftAndSelectionConsistent() {
        let store = ChatStore()
        let id = store.selected
        store.draft("草稿")
        store.rename(id, to: "  第一稿 ")
        store.toggleArchive(id)
        #expect(store.selected != id)
        #expect(store.items.first(where: { $0.id == id })?.archived == true)
        store.toggleArchive(id)
        store.select(id)
        #expect(store.current.title == "第一稿")
        #expect(store.current.draft == "草稿")
        store.deleteThread(id)
        #expect(store.current.id != id)
        #expect(!store.items.contains { $0.id == id })
    }
}
