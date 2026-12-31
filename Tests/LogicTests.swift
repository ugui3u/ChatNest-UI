import Testing
import Foundation
#if SWIFT_PACKAGE
    @testable import NestLogic
#else
    @testable import ChatNest
#endif

struct LogicTests {
    @Test func generatedPhotoSurvivesRestore() throws {
        var state = ReplyState()
        var messages = [Message(.user, "/画图 黑猫")]
        let photo = "data:image/jpeg;base64,/9j/2Q=="
        state.apply(ReplyEvent(type: "activity", generatingImage: true), to: &messages)
        #expect(state.pending?.generatingImage == true)
        state.apply(ReplyEvent(type: "image", photo: photo, text: "小黑猫"), to: &messages)
        let restored = try JSONDecoder().decode([Message].self, from: JSONEncoder().encode(messages))
        #expect(restored.count == 2 && state.pending == nil)
        #expect(restored.last?.attachment?.photo == photo)
        #expect(restored.last?.text == "小黑猫")
        #expect(restored.last?.activity?.seconds != nil)
    }

    @Test @MainActor func branchAndRetryRetainOriginalInput() async throws {
        let store = ChatStore()
        store.newChat(project:"reading")
        var requests: [Request] = []
        store.liveReply = { request in
            requests.append(request)
            return ReplyStream { $0.yield(ReplyEvent(type: "delta", text: "结果")); $0.finish() }
        }
        func settle() async throws {
            for _ in 0..<100 where store.active { try await Task.sleep(for: .milliseconds(2)) }
            #expect(store.phase == .idle)
        }
        store.quote("带格式的原文🌙\n下一行")
        store.send("引用", attachment: ChatAttachment(name: "test.txt", text: "附件"))
        try await settle()
        let sent = try #require(store.current.messages[0].sentAt)
        let replied = try #require(store.current.messages[1].sentAt)
        #expect(sent <= replied)
        store.retry(at: store.current.messages[1].id)
        try await settle()
        #expect(requests[0].history == requests[1].history)
        #expect(requests[1].history.last?.quote == "带格式的原文🌙\n下一行")
        #expect(requests[1].history.last?.attachment?.text == "附件")
        store.send("下一轮")
        try await settle()
        store.draft("别丢")
        let source = store.current
        store.branch(at: source.messages[1].id)
        #expect(store.selected != source.id && store.current.branch?.parent == source.id)
        #expect(store.current.messages == Array(source.messages.prefix(2)))
        #expect(store.current.draft.isEmpty && requests.count == 3)
        let saved = try JSONEncoder().encode(store.current)
        let restored = try JSONDecoder().decode(ThreadRecord.self, from: saved)
        #expect(restored == store.current)
        #expect(restored.projectKey == "reading")
        store.assignProject(nil, to: restored.id)
        #expect(store.current.projectKey == nil)
        store.select(source.id)
        store.retry(at: source.messages[1].id, search: true)
        try await settle()
        #expect(store.selected != source.id && requests.last?.searchOnce == true)
        #expect(store.current.projectKey == "reading")
        #expect(requests.last?.history == requests.first?.history)
        store.select(source.id)
        #expect(store.current == source)
    }

    @Test func messageTimesAndGaps() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 8 * 3600))
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 1, day: 2, hour: 0, minute: 3)))
        let before = now.addingTimeInterval(-3600)
        #expect(ChatPresentation.messageTime(now, now: now, calendar: calendar) == "今天 00:03")
        #expect(ChatPresentation.messageTime(before, now: now, calendar: calendar) == "昨天 23:03")
        let dec31 = try #require(calendar.date(from: DateComponents(year: 2025, month: 12, day: 31, hour: 9, minute: 5)))
        #expect(ChatPresentation.messageTime(dec31, now: before, calendar: calendar) == "昨天 09:05")
        #expect(ChatPresentation.messageTime(dec31, now: now, calendar: calendar) == "12月31日 09:05")
        #expect(ChatPresentation.messageTime(nil).isEmpty)
        var prompt = Message(.user, "新消息")
        #expect(!ChatPresentation.showsTimeDivider(prompt, after: before))
        prompt.sentAt = now
        #expect(!ChatPresentation.showsTimeDivider(prompt, after: nil))
        #expect(!ChatPresentation.showsTimeDivider(prompt, after: before.addingTimeInterval(1)))
        #expect(ChatPresentation.showsTimeDivider(prompt, after: before))
        #expect(ChatPresentation.showsTimeDivider(prompt, after: before.addingTimeInterval(-1)))
        var answer = Message(.assistant, "回复")
        answer.sentAt = now
        #expect(!ChatPresentation.showsTimeDivider(answer, after: before))
    }

    @Test func testPresentation() {
        #expect(ChatPresentation.replyModelLabel("gpt-5.6-sol") == "已使用 GPT-5.6 Sol")
        #expect(ChatPresentation.replyModelLabel("6.3 Astra") == "已使用 GPT-6.3 Astra")
        #expect(ChatPresentation.replyModelLabel("custom") == "已使用 custom")
        #expect(ChatPresentation.replyModelLabel(nil) == "模型未记录")
        #expect(ChatPresentation.modelTitle("gpt-5.6-sol") == "5.6 Sol")
        #expect(ChatPresentation.modelTitle("gpt-5.1") == "GPT-5.1")
        #expect(ChatPresentation.modelTitle("gpt-4o") == "GPT-4o")
        #expect(ChatPresentation.replyModelLabel("gpt-5.1") == "已使用 GPT-5.1")
        #expect(ChatPresentation.replyModelLabel("gpt-4o") == "已使用 GPT-4o")
        #expect(ChatPresentation.modelTitle("gpt-6.3-astra") == "6.3 Astra")
        #expect(ChatPresentation.modelTitle("custom-model") == "custom-model")
        for count in [0, 1, 39, 40, 41, 80, 2594] {
            var offset = 0
            var end = count
            repeat {
                let page = ChatPresentation.page(count: count, offset: offset)
                #expect(page.upperBound == end)
                #expect(page.count <= 40)
                #expect(page.count > 0 || count == 0)
                end = page.lowerBound
                offset += 1
            } while end > 0 && offset <= count
            #expect(end == 0)
        }
    }

    @Test func renderTablesWithoutChangingCodeOrProse() {
        let md = "开头\r\n| 名称 | 时间 | 数量 |\r\n|:---|:---:|---:|\r\n| 甲\\|乙 | `a|b` | 2 |\r\n| 后续 | 明天 |\r\n结尾"
        #expect(Block.parse(md) == [
            .paragraph("开头"),
            .table(MarkdownTable(columns: [.left, .center, .right],
                rows: [["名称","时间","数量"],["甲|乙","`a|b`","2"],["后续","明天",""]])),
            .paragraph("结尾")
        ])
        #expect(Block.parse("甲 | 乙\n- | -\n1 | 2").count == 1)
        #expect(Block.parse("甲 | 乙\n普通文字") == [.paragraph("甲 | 乙\n普通文字")])
        #expect(Block.parse("```text\n| 甲 | 乙 |\n|--|--|\n\n```") == [.code("text", "| 甲 | 乙 |\n|--|--|\n")])
        #expect(Block.parse("~~~txt\n# 1\n~~~") == [.code("txt","# 1")])
        let head = "|甲|乙|\n|:--|--:|\n"
        #expect(Block.parse(head + "|一", streaming: true) == [
            .table(MarkdownTable(columns: [.left,.right], rows: [["甲","乙"],["一",""]]))])
        #expect(Block.parse("|甲|乙|\n|---|:", streaming: true) == [
            .table(MarkdownTable(columns: [.left,.left], rows: [["甲","乙"]]))])
        #expect(Block.parse("- [x] 一\n- [ ] 二") == [.bullet("☑","一"),.bullet("☐","二")])
    }

    @Test func inlineChineseAndImportedComponents() {
        let original = "这是**“重点”**的例子"
        #expect(String(Block.inlineText(original).characters) == original)
        #expect(String(Block.inlineText("**重点**").characters) == "重点")
        #expect(String(Block.inlineText("`**原样**`和`<br>`").characters) == "**原样**和<br>")
        #expect(String(Block.inlineText("第一行<br/>第二行").characters) == "第一行\n第二行")
        #expect(String(Block.inlineText("<WritingBlock id=\"x\">文字</WritingBlock><Cite ref=\"x\"/>").characters) == "文字〔引用〕")
        let card = "<card>\n<text>活动日程</text>\n</card>"
        #expect(Block.parse(card) == [.imported("卡片","活动日程",card)])
    }


    @Test func testBlocksDuringUnfinishedStream() {
        #expect(
            Block.parse("## 标题\n\n1. Hello\n- 世界\n> OK\n---\n```swift\n    foo()") == [
                .title(2, "标题"), .bullet("1.", "Hello"), .bullet("•", "世界"), .quote("OK"), .rule,
                .code("swift", "    foo()"),
            ])
    }
    @Test func drawerRevealAndTravel() {
        #expect(DrawerGesture.reveal(0.22) == 0)
        #expect(abs(DrawerGesture.reveal(0.37) - 0.5) < 0.001)
        #expect(DrawerGesture.reveal(0.5) == 1)
        #expect(DrawerGesture.travel(width: 402, start: 310, opening: true) == 80)
        #expect(DrawerGesture.travel(width: 402, start: 92, opening: false) == 80)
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

struct SearchProgressTests {
    @Test func searchAfterFirstText() {
        var state = ReplyState()
        var messages = [Message(.user, "看看")]
        state.apply(ReplyEvent(type: "delta", text: "先查一下"), to: &messages)
        state.apply(ReplyEvent(type: "activity", text: "先查一下", sites: [], searching: true, reset: true), to: &messages)
        #expect(!state.writing)
        #expect(messages.count == 1)
        state.apply(ReplyEvent(type: "delta", text: "结论"), to: &messages)
        state.apply(
            ReplyEvent(type: "activity", text: "先查一下", sites: ["https://example.org"], searching: true), to: &messages)
        state.apply(ReplyEvent(type: "annotated", text: "结论 ([来源](https://example.org))"), to: &messages)
        #expect(messages.count == 2)
        #expect(messages.last?.activity?.sites.count == 1)
        #expect(messages.last?.activity?.text == "先查一下")
        #expect(messages.last?.activity?.seconds != nil)
        #expect(messages.last?.text == "结论 ([来源](https://example.org))")
        #expect(state.pending == nil)
    }
}

struct AutomaticTitleTests {
    @MainActor @Test func titleStaysOnOriginalThreadAndRespectsEdits() async throws {
        let store = ChatStore()
        store.replace(with: [], model: "sol")
        store.liveReply = { _ in
            AsyncThrowingStream {
                $0.yield(ReplyEvent(type: "delta", text: "穿上雨靴。"))
                $0.finish()
            }
        }
        var calls = 0
        var finish: CheckedContinuation<String?, Never>?
        store.generateTitle = { model, question, answer in
            #expect(model == "sol")
            #expect(question == "下雨去哪里玩")
            #expect(answer == "穿上雨靴。")
            calls += 1
            return await withCheckedContinuation { finish = $0 }
        }
        for mode in ["switch", "manual", "delete", "failure"] {
            store.newChat()
            let original = store.selected
            store.send("下雨去哪里玩")
            for _ in 0..<100 where finish == nil { try await Task.sleep(for: .milliseconds(2)) }
            #expect(!store.active)
            let resume = try #require(finish)
            finish = nil
            if mode == "manual" { store.rename(original, to: "我改的") }
            if mode == "delete" { store.deleteThread(original) }
            store.newChat()
            resume.resume(returning: mode == "failure" ? nil : "雨天散步")
            for _ in 0..<10 { await Task.yield() }
            let title = store.items.first { $0.id == original }?.title
            #expect(store.current.title == "新聊天")
            switch mode {
            case "manual": #expect(title == "我改的")
            case "delete": #expect(title == nil)
            case "failure": #expect(title == "下雨去哪里玩")
            default: #expect(title == "雨天散步")
            }
        }
        #expect(calls == 4)
    }
}

struct ImagePreviewTests {
    @Test @MainActor func demoIsLocalAndCancellable() async throws {
        let store = ChatStore()
        var contacted = false
        store.liveReply = { _ in
            contacted = true
            return ReplyStream { $0.finish() }
        }
        store.send(ImageDemo.command)
        #expect(store.current.messages.last?.imageDemo == true)
        #expect(store.phase == .waiting)
        store.stop()
        try await Task.sleep(for: .milliseconds(600))
        #expect(store.phase == .idle)
        #expect(store.response.pending == nil)
        #expect(store.current.messages.count == 1)
        #expect(!contacted)
        store.send(ImageDemo.prompt)
        #expect(contacted)
    }

    @Test func imageCardSurvivesArchive() throws {
        var messages: [Message] = []
        var state = ReplyState()
        state.apply(ReplyEvent(type: "activity", text: ImageDemo.intro, demo: true, imagePreview: true), to: &messages)
        #expect(state.pending?.imagePreview == true)
        state.apply(ReplyEvent(type: "delta", text: ImageDemo.caption), to: &messages)
        #expect(state.pending == nil)
        let saved = try JSONEncoder().encode(messages)
        let restored = try JSONDecoder().decode([Message].self, from: saved)
        #expect(restored.first?.activity?.imagePreview == true)
        #expect(restored.first?.activity?.demo == true)
        #expect(ChatPresentation.elapsedLabel(65) == "1m 5s")
    }
}
