import Testing
#if SWIFT_PACKAGE
    @testable import NestLogic
#else
    @testable import ChatNest
#endif

struct LogicTests {
    @Test func testBlocksDuringUnfinishedStream() {
        #expect(
            Block.parse("## 标题\n\n1. Hello\n- 世界\n> OK\n---\n```swift\n    foo()") ==
            [
                .title(2, "标题"), .bullet("1.", "Hello"), .bullet("•", "世界"), .quote("OK"), .rule,
                .code("swift", "    foo()"),
            ])
    }
    @Test func testSwipeCancelAndVelocity() {
        #expect(!DrawerGesture.settle(progress: 0.9, velocity: 700, wasOpen: false, cancelled: true))
        #expect(DrawerGesture.settle(progress: 0.1, velocity: 700, wasOpen: false, cancelled: false))
        #expect(!DrawerGesture.settle(progress: 0.6, velocity: -700, wasOpen: true, cancelled: false))
    }
    @Test @MainActor func testStopAndSwitch() async throws {
        let store = ChatStore(service: MockService(delay: 5, step: 2))
        store.send("   ")
        #expect(store.current.messages.isEmpty)
        store.quote("摘录")
        store.send("你好")
        store.send("重复")
        #expect(store.current.messages.count == 1)
        #expect(store.current.messages.first?.quote == "摘录")
        store.stop()
        try await Task.sleep(nanoseconds: 20_000_000)
        #expect(store.current.messages.count == 1)
        store.retry()
        let target = store.items[1]
        store.select(target.id)
        try await Task.sleep(nanoseconds: 20_000_000)
        #expect(store.current.messages == target.messages)
        #expect(!store.active)
    }

    @Test @MainActor func testErrorThenRecovery() async throws {
        let store = ChatStore(service: MockService(delay: 1, step: 0))
        store.send("/error")
        for _ in 0..<200 where store.active { try await Task.sleep(nanoseconds: 5_000_000) }
        #expect(store.phase == .failed)
        store.send("星空🌌")
        for _ in 0..<200 where store.active { try await Task.sleep(nanoseconds: 5_000_000) }
        #expect(store.phase == .idle)
        #expect(store.current.messages.last?.text == Samples.markdown)
    }

    @Test @MainActor func testQuotedDraftSurvivesSwitchAndClearsOnSend() {
        let store = ChatStore()
        let original = store.selected
        store.draft("中文草稿🌙")
        store.quote("摘录")
        store.newChat()
        #expect(store.current.quote == nil)
        store.select(original)
        #expect(store.current.draft == "中文草稿🌙")
        #expect(store.current.quote == "摘录")
        store.send(store.current.draft)
        #expect(store.current.messages.last?.quote == "摘录")
        #expect(store.current.draft.isEmpty)
        #expect(store.current.quote == nil)
        store.stop()
    }

    @Test @MainActor func testDraftIsolation() async {
        let store = ChatStore()
        let id = store.selected
        store.draft("未发")
        store.newChat()
        #expect(store.current.draft.isEmpty)
        store.select(id)
        #expect(store.current.draft == "未发")
    }

    @Test @MainActor func testStopKeepsPartialAndRegenerateReplacesIt() async throws {
        let store = ChatStore(service: MockService(delay: 1, step: 5))
        store.send("hello")
        for _ in 0..<100 where store.phase == .waiting {
            try await Task.sleep(nanoseconds: 2_000_000)
        }
        #expect(store.phase == .writing)
        store.stop()
        let partial = store.current.messages
        #expect(partial.count == 2)
        #expect(partial.last?.text != Samples.markdown)
        try await Task.sleep(nanoseconds: 20_000_000)
        #expect(store.current.messages == partial)
        store.retry()
        #expect(store.current.messages.count == 1)
        #expect(store.phase == .waiting)
        store.stop()
    }
}
