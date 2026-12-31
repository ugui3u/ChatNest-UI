#if !SWIFT_PACKAGE
    import Foundation
    import Testing
    import UIKit
    @testable import ChatNest

    @MainActor struct HarnessTests {
        @Test func replyCacheCountsOnlyGenerationAcrossRounds() {
            func row(_ stage: String, _ input: Int, _ cached: Int?) -> UsageRow {
                let call = UsageCall(id: 1, turn: 1, stage: stage, input: input, output: 1, cached: cached, write: 0)
                return UsageRow(start: 900, model: "shared", input: input, output: 1, cached: cached ?? 0,
                                measured: cached == nil ? 0 : input, calls: 1, incomplete: 0, call: call)
            }
            let auxiliary = [row("gate", 900, 0), row("search", 80, 0), row("index", 20, 0)]
            let reply = auxiliary + [row("main", 4000, 3900)]
            #expect(UsageTotals.primaryReply(reply).rate == 3900.0 / 4000)
            #expect(UsageTotals(reply).rate == 3900.0 / 5000)
            let rounds = reply + [row("main", 200, 0), row("main", 800, nil)]
            #expect(UsageTotals.primaryReply(rounds).rate == 3900.0 / 4200)
            #expect(UsageTotals.primaryReply([row("codex", 100, 92)]).rate == 0.92)
            #expect(UsageTotals.primaryReply([row("main", 100, 0)]).rate == 0)
            #expect(UsageTotals.primaryReply(auxiliary + [row("main", 100, nil)]).rate == nil)
            #expect(UsageTotals.primaryReply(auxiliary).rate == nil)
        }

        @Test func usageSummaryRetainsPricePrecisionAndMissingValues() throws {
            var cost = UsageCost()
            cost.usd = try #require(Decimal(string: "3.456789123"))
            let row = UsageRow(start: 900, model: "test", input: 2000000, output: 50000, cached: 1500000,
                               measured: 2000000, calls: 100, incomplete: 0, cost: cost)
            let summary = UsageTotals([row])
            #expect(summary.price() == "$3.46")
            #expect(summary.price(exact: true) == "$3.456789123")
            #expect(summary.total == 2050000 && summary.hasInput && summary.hasOutput)
            var missing = UsageRow(start: 900, model: "test", input: 0, output: 0, cached: 0,
                                   measured: 0, calls: 1, incomplete: 1)
            #expect(UsageTotals([missing]).tokenText == "—")
            #expect(UsageTotals([missing]).price() == "—")
            missing.cost = UsageCost(subscription: 1)
            #expect(UsageTotals([missing]).price() == "订阅")
            let report = UsageReport(rows: [row], period: .week, now: Date(timeIntervalSince1970: 1200))
            #expect(report.rangeLabel == report.bars[0].id + " – " + report.bars[6].id)
        }

        @Test func usageTracksStreamReplacementBranchAndRetry() async throws {
            let id = UUID(), next = UUID()
            var state = ReplyState()
            var messages = [Message(.user, "问题")]
            state.apply(ReplyEvent(type: "usageReceipt", receipt: id), to: &messages)
            state.apply(ReplyEvent(type: "delta", text: "准备搜索"), to: &messages)
            state.apply(ReplyEvent(type: "activity", reset: true), to: &messages)
            state.apply(ReplyEvent(type: "delta", text: "结果"), to: &messages)
            #expect(messages.count == 2 && messages[0].usageReceipt == nil)
            let saved = try JSONEncoder().encode(messages)
            let restored = try JSONDecoder().decode([Message].self, from: saved)
            #expect(restored[1].usageReceipt == id)
            let store = ChatStore()
            let source = ThreadRecord(title: "test", messages: restored)
            store.replace(with: [source], model: "mock", restoring: source.id)
            store.branch(at: restored[1].id)
            #expect(store.current.branch?.parent == source.id)
            #expect(store.current.messages.last?.usageReceipt == id)
            store.liveReply = { _ in
                AsyncThrowingStream { stream in
                    stream.yield(ReplyEvent(type: "usageReceipt", receipt: next))
                    stream.yield(ReplyEvent(type: "delta", text: "新答案"))
                    stream.finish()
                }
            }
            store.retry(at: restored[1].id)
            for _ in 0..<100 where store.active { try await Task.sleep(for: .milliseconds(5)) }
            #expect(store.current.messages.last?.usageReceipt == next)
            #expect(store.items.last?.messages.last?.usageReceipt == id)
        }

        @Test func toolMovesInsertAndPersistWithoutChangingPin() throws {
            let key = "ChatNest.tools.\(UUID().uuidString)"
            let defaults = try #require(UserDefaults(suiteName: key))
            defer { defaults.removePersistentDomain(forName: key) }
            let workspace = Workspace(defaults: defaults)
            workspace.pinned = .usage
            workspace.query = "财"
            workspace.sortingTools = true
            #expect(workspace.matches == ToolCard.allCases)
            workspace.moveTool(.finances, to: 1)
            #expect(workspace.order.prefix(3).elementsEqual([.codex, .finances, .projects]))
            workspace.moveTool(.codex, to: 8)
            let next = Workspace(defaults: defaults)
            #expect(!next.sortingTools && next.pinned == .usage)
            #expect(next.order == workspace.order && next.order.first == .finances)
            #expect(next.order[8] == .codex && Set(next.order) == Set(ToolCard.allCases))
        }

        @Test func usageTurnsRetainCallsWithTheSameTimestamp() throws {
            let raw = #"""
            [{"start":999,"model":"a","input":100,"output":5,"cached":60,"measured":100,"calls":1,"incomplete":0,
              "call":{"id":1,"turn":1,"stage":"main","input":100,"output":5,"cached":60,"write":25},
              "cost":{"usd":0.003,"ordinary":0.001,"read":0.0002,"write":0.0008,"output":0.001,"subscription":0,"unknown":0,"unsplit":0,"assumed":0}},
             {"start":999,"model":"b","input":0,"output":0,"cached":0,"measured":0,"calls":1,"incomplete":1,
              "call":{"id":2,"turn":1,"stage":"gate"}},
             {"start":999,"model":"a","input":50,"output":0,"cached":0,"measured":50,"calls":1,"incomplete":0,
              "call":{"id":3,"turn":2,"stage":"main","input":50,"output":0,"cached":0}}]
            """#
            let rows = try JSONDecoder().decode([UsageRow].self, from: Data(raw.utf8))
            let report = UsageReport(rows: rows, period: .all, now: Date(timeIntervalSince1970: 1200))
            let turns = report.turns(at: nil)
            #expect(turns.map(\.id) == [2, 1])
            #expect(turns[0].totals.rate == 0 && turns[1].totals.rate == 0.6)
            #expect(turns[1].calls[1].call?.cached == nil)
            #expect(turns[1].totals.cost.usd == Decimal(string: "0.003"))
            #expect(turns[1].totals.cost.unknown == 1 && turns[1].totals.incomplete == 1)
            #expect(report.turns(at: 0, model: "b").first?.totals.rate == nil)
            #expect(report.turns(at: 0, model: "b").first?.reportedTokens == nil)
            #expect(turns[1].reportedTokens == 105)
            #expect(report.turns(at: 0, model: "a").last?.totals.calls == 1)
            #expect(report.turns(at: 1).isEmpty)
        }

        @Test func restoresSelectedChatPerServiceAndRespectsANewChat() throws {
            let key = "ChatNest.restore.\(UUID().uuidString)"
            let defaults = try #require(UserDefaults(suiteName: key))
            defer { defaults.removePersistentDomain(forName: key) }
            let serviceA = URL(fileURLWithPath: "/sessions/a.json")
            let a = ThreadRecord(title: "a", messages: [Message(.user, "第一条")], updatedAt: .distantPast)
            let b = ThreadRecord(title: "b", messages: [Message(.user, "第二条")], projectKey: "project")
            let saved = Workspace(defaults: defaults)
            saved.sessionURL = serviceA
            #expect(saved.previousThread(in: [a,b]) == b.id)
            saved.rememberThread(a)
            let reopened = Workspace(defaults: defaults)
            reopened.sessionURL = serviceA
            let store = ChatStore()
            func load(_ rows: [ThreadRecord]) {
                store.replace(with: rows, model: "test", restoring: reopened.previousThread(in: rows))
            }
            load([b,a])
            #expect(store.selected == a.id)
            reopened.sessionURL = URL(fileURLWithPath: "/sessions/b.json")
            load([b,a])
            #expect(store.selected == b.id)
            reopened.sessionURL = serviceA
            load([b])
            #expect(store.current.messages.isEmpty)
            var archived = a
            archived.archived = true
            load([b, archived])
            #expect(store.current.messages.isEmpty)
            reopened.rememberThread(store.current)
            load([b,a])
            #expect(store.current.messages.isEmpty)
            reopened.rememberThread(b)
            reopened.general.start = .chat
            load([b,a])
            #expect(store.current.messages.isEmpty)
            reopened.general.start = .last
            load([b,a])
            #expect(store.current.projectKey == "project")
            defaults.set(4, forKey: "lastTab")
            #expect(Workspace(defaults: defaults).initialTab == .tools)
            reopened.rememberHub(.usage)
            #expect(reopened.previousHub?.0 == .usage)
            reopened.rememberHub(.projects, project: "project")
            #expect(reopened.previousHub?.0 == .projects && reopened.previousHub?.1 == nil)
            reopened.rememberHub(nil)
            #expect(reopened.previousHub == nil)
        }

        @Test func greetingsVaryAndPreserveNickname() {
            for hour in 0..<24 {
                let copy = (0..<3).map { Greeting.copy(hour: hour, variation: $0, nickname: " 莺 ") }
                #expect(copy.allSatisfy { $0.0.hasSuffix("，莺") && !$0.0.contains("✌") })
                #expect(Set(copy.map { $0.1 }).count == 3)
            }
            #expect(Greeting.copy(hour: 12, variation: 0, nickname: " ").0 == "中午好")
            #expect(Greeting.copy(hour: 19, variation: 1, nickname: "").0 == "晚上好")
        }

        @Test func costsCountCacheOnceAndKeepUnpricedCallsSeparate() throws {
            let raw = #"""
            [{"start":900,"model":"a","input":100,"output":20,"cached":40,"measured":100,"calls":3,"incomplete":1,
              "cost":{"usd":0.0011,"ordinary":0.0002,"read":0.00002,"write":0.00028,"output":0.0006,"subscription":1,"unknown":1,"unsplit":0,"assumed":1}},
             {"start":1800,"model":"a","input":10,"output":0,"cached":0,"measured":0,"calls":1,"incomplete":0},
             {"start":1800,"model":"b","input":50,"output":0,"cached":0,"measured":50,"calls":1,"incomplete":0,
              "cost":{"usd":0.000001,"ordinary":0.000001,"read":0,"write":0,"output":0,"subscription":0,"unknown":0,"unsplit":0,"assumed":0}}]
            """#
            let rows = try JSONDecoder().decode([UsageRow].self, from: Data(raw.utf8))
            let report = UsageReport(rows: rows, period: .all, now: Date(timeIntervalSince1970: 2000))
            let cost = report.totals.cost
            #expect(report.totals.priced == 2)
            #expect(cost.usd == Decimal(string: "0.001101"))
            #expect(cost.usd == cost.ordinary + cost.write + cost.read + cost.output)
            #expect(report.models.first?.value.cost.read == Decimal(string: "0.00002"))
            #expect(cost.unknown == 2 && cost.subscription == 1)
        }

        @Test func usageWeightsCacheByReportedInputAndUsesLocalDays() throws {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try #require(TimeZone(secondsFromGMT: 8 * 3600))
            let now = Date(timeIntervalSince1970: 16 * 3600 + 60)
            func row(_ age: Double, _ input: Int, _ cached: Int, _ known: Int, _ model: String) -> UsageRow {
                UsageRow(start: now.timeIntervalSince1970 - age, model: model, input: input, output: 5,
                         cached: cached, measured: known, calls: 1, incomplete: 0)
            }
            let rows = [row(0, 100, 0, 100, "a"), row(120, 900, 800, 900, "a"),
                        row(120, 500, 0, 0, "b"), row(7*86400, 50, 0, 0, "a")]
            let week = UsageReport(rows: rows, period: .week, now: now, calendar: calendar)
            #expect(week.bars.count == 7 && week.models.count == 2)
            #expect(week.totals.rate == 0.8 && week.totals.total == 1515)
            #expect(week.models[1].value.rate == nil)
            #expect(week.details(5).totals.total == 1410)
            #expect(week.details(6).models.count == 1)
            let today = UsageReport(rows: rows, period: .today, now: now, calendar: calendar)
            #expect(today.totals.rate == 0 && today.bars.first?.value.total == 105)
            for period in UsagePeriod.allCases {
                let report = UsageReport(rows: rows, period: period, now: now, calendar: calendar)
                #expect(report.bars.reduce(0) { $0 + $1.value.total } == report.totals.total)
            }
        }

        @Test func refreshModelPickerPreservesTheOpenChatAndRejectsStaleConnections() throws {
            let store = ChatStore(fixture: "夜空笔记")
            let chat = ChatController(store: store)
            chat.workspace = Workspace(defaults: nil)
            var server = try HarnessConnection(address: "https://example.org", token: "paired")
            let sol = HarnessModel(id: "gpt-5.6-sol", search: true, adjustable: true)
            let reasoning = HarnessModel(id: "gpt-5.1", search: true, adjustable: true)
            let automatic = HarnessModel(id: "gpt-4o", search: true, adjustable: false)
            server.models = [sol]
            server.search = true
            chat.workspace.connection = server
            store.model = sol.id
            store.effort = 5
            let selected = store.selected
            chat.composer.reset("草稿", quote: nil)
            chat.updateModel()
            #expect(chat.modelChoices.count == 1)
            server.models = [sol, reasoning, automatic]
            server.search = false
            #expect(chat.refreshModels(server))
            #expect(chat.modelChoices.map { ChatPresentation.modelTitle($0.id) } == ["5.6 Sol", "GPT-5.1", "GPT-4o"])
            #expect(chat.workspace.connection?.search == true)
            #expect(store.model == sol.id && chat.effort.level == 5)
            #expect(chat.effort.levels == ["轻度", "中", "高", "极高", "最高"])
            #expect(chat.effort.levelTitle == "最高")
            store.model = reasoning.id
            chat.updateModel()
            #expect(chat.effort.levels == ["轻度", "中", "高"])
            #expect(chat.effort.level == 3)
            #expect(chat.effort.levelTitle == "高")
            store.model = automatic.id
            #expect(chat.refreshModels(server))
            #expect(chat.effort.levels.isEmpty)
            #expect(!chat.effort.isFast && chat.effort.levelTitle == "自动")
            #expect(chat.modelChoices.count == 3)
            var stale = try HarnessConnection(address: "https://example.org", token: "old")
            stale.models = [sol]
            #expect(!chat.refreshModels(stale))
            #expect(store.model == automatic.id)
            server.models = [sol]
            #expect(chat.refreshModels(server))
            #expect(store.model == sol.id && chat.effort.level == 5)
            #expect(chat.usesDefaultModel)
            #expect(chat.composer.draftText == "草稿")
            #expect(store.selected == selected)
        }

        @Test func defaultTracksServiceOrderWhileExplicitModelStaysPinned() throws {
            let chat = ChatController(store: ChatStore())
            chat.workspace = Workspace(defaults: nil)
            var server = try HarnessConnection(address: "https://example.org", token: "paired")
            let sol = HarnessModel(id: "gpt-5.6-sol", search: true, adjustable: true)
            let other = HarnessModel(id: "gpt-4o", search: true, adjustable: false)
            server.models = [sol, other]
            chat.workspace.connection = server
            chat.selectModel(nil)
            #expect(chat.store.model == sol.id && chat.usesDefaultModel)
            server.models.reverse()
            chat.refreshModels(server)
            #expect(chat.store.model == other.id)
            chat.selectModel(other.id)
            server.models.reverse()
            chat.refreshModels(server)
            #expect(!chat.usesDefaultModel && chat.store.model == other.id)
            chat.selectModel("missing")
            #expect(chat.store.model == other.id)
            chat.selectModel(nil)
            #expect(chat.store.model == sol.id)
        }

        @Test func importedDetailsOnlyFillMissingFieldsForMatchingMessages() throws {
            var reply = Message(.assistant, "答复")
            let json = """
            {"\(reply.id.uuidString)":{"sentAt":1725000000.5,"modelID":"gpt-6.3-astra-wm"}}
            """
            let details = ImportedMessageDetails(data: Data(json.utf8))
            let displayed = details.display(reply)
            #expect(displayed.sentAt == Date(timeIntervalSince1970: 1725000000.5))
            #expect(ChatPresentation.replyModelLabel(displayed.modelID) == "已使用 GPT-6.3 Astra")
            #expect(reply.sentAt == nil && reply.modelID == nil)
            let other = Message(.assistant, reply.text)
            #expect(details.display(other) == other)
            #expect(ImportedMessageDetails(data: Data("invalid".utf8)).display(reply) == reply)
            reply.sentAt = .now
            reply.modelID = "custom"
            #expect(details.display(reply) == reply)
        }

        @Test func generatedImageNotReuploaded() {
            var reply = Message(.assistant, "画好了")
            reply.attachment = ChatAttachment(name: "生成图像.jpg", photo: "data:image/jpeg;base64,/9j/2Q==")
            #expect(HarnessConnection.Row(reply).attachment == nil)
            var prompt = Message(.user, "看看")
            prompt.attachment = reply.attachment
            #expect(HarnessConnection.Row(prompt).attachment == reply.attachment)
        }

        @Test func rotatingSnapshotsMergeWithoutReplacing() throws {
            let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: dir) }
            let file = dir.appending(path: "test.json")
            var m = Message(.user, "读取")
            m.attachment = ChatAttachment(name: "note.txt", text: "春天")
            let row = ThreadRecord(title: "保留", messages: [m])
            let archive = SessionArchive(chats: [row],kernel: [],model:"test")
            try JSONEncoder().encode(archive).write(to:file)
            for day in 1...6 {
                try SessionBackup.snapshot(file,now:Date(timeIntervalSince1970: Double(day * 86400)))
            }
            let backups = SessionBackup.list(file)
            #expect(backups.count == 3)
            let recovered = try SessionBackup.decode(Data(contentsOf: try #require(backups.first)))
            let store = ChatStore()
            store.replace(with: [], model:"test")
            #expect(store.mergeMissing(recovered.chats) == 1)
            store.rename(row.id,to:"改名")
            #expect(store.mergeMissing(recovered.chats) == 0)
            store.select(row.id)
            #expect(store.current.title == "改名")
            #expect(store.current.messages.first?.attachment?.text == "春天")
            #expect(throws: (any Error).self) { try SessionBackup.decode(Data("broken".utf8)) }
        }

        @Test func readPDFPhotoAndText() async throws {
            let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: dir) }
            let url = dir.appending(path: "c.txt")
            try Data("示例文本".utf8).write(to:url)
            let file = await KernelAttachment.readFile(url)
            #expect(file?.payload?.text == "示例文本")
            try Data([0,1,2]).write(to:url)
            let invalid = await KernelAttachment.readFile(url)
            #expect(invalid == nil)
            let pdf = dir.appending(path: "p.pdf")
            let renderer = UIGraphicsPDFRenderer(bounds:CGRect(x:0,y:0,width:250,height:200))
            try renderer.writePDF(to:pdf) { context in
                context.beginPage()
                ("CN-6334" as NSString).draw(at:CGPoint(x:30,y:30),withAttributes:nil)
            }
            let parsed = await KernelAttachment.readFile(pdf)
            #expect(parsed?.payload?.text?.contains("CN-6334") == true)
            let raw = UIGraphicsImageRenderer(size:CGSize(width:60,height:80)).image { ctx in
                UIColor.blue.setFill()
                ctx.fill(CGRect(x:0,y:0,width:60,height:80))
            }
            let result = await KernelAttachment.readPhoto(try #require(raw.pngData()),live:true)
            let image = try #require(result?.payload)
            #expect(KernelAttachment(image).photo != nil)
            let composer = Composer()
            composer.file = image
            #expect(!composer.submit.isHidden)
            #expect(composer.preview.accessibilityLabel == "照片.jpg")
            composer.reset("")
            #expect(composer.file == nil)
            #expect(composer.submit.isHidden)
        }

        @Test func cleanPreferences() {
            let store = PreferenceStore(defaults: nil, scope: "test")
            #expect(!store.value.enabled)
            #expect(store.value.notes.isEmpty)
            #expect(store.value.behavior.chat.isEmpty)
            #expect(store.value.behavior.kernel.isEmpty)
        }

        @Test func conversationRoundTrip() throws {
            var row = ThreadRecord(
                title: "旅行", messages: [Message(.user, "日期", quote: "原问题"), Message(.assistant, "今天")])
            row.pinned = true
            let data = try JSONEncoder().encode(row)
            let copy = try JSONDecoder().decode(ThreadRecord.self, from: data)
            #expect(copy.id == row.id)
            #expect(copy.pinned)
            #expect(copy.messages == row.messages)
        }

        @Test func importWebPreset() throws {
            let json = #"{"chat":"你好","kernel":"计划","tone":"专业可靠","warmth":1,"enthusiasm":0,"lists":0,"emoji":2}"#
            var profile = try JSONDecoder().decode(ResponsePreferences.self, from: Data(json.utf8))
            #expect(profile.isValidPreset)
            profile.emoji = 6
            #expect(!profile.isValidPreset)
        }

        @Test func retryEncodesSameQuoteExactlyOnce() throws {
            let store = ChatStore()
            var requests: [[HarnessConnection.Row]] = []
            store.liveReply = { input in
                requests.append(input.history.map(HarnessConnection.Row.init))
                return ReplyStream { $0.finish() }
            }
            store.quote("原句🌙")
            store.send("继续")
            store.stop()
            store.retry()
            store.stop()
            #expect(requests.count == 2)
            for rows in requests {
                let data = try JSONEncoder().encode(rows)
                let json = try #require(JSONSerialization.jsonObject(with: data) as? [[String:String]])
                #expect(json == [["role":"user","text":"继续","quote":"原句🌙"]])
            }
        }

        @Test func endpointValidation() throws {
            #expect(throws: HarnessError.self) { try HarnessConnection(address: "http://example.org", token: "") }
            #expect(throws: HarnessError.self) { try HarnessConnection(address: "https://user@example.org", token: "") }
            let client = try HarnessConnection(address: "http://127.0.0.1:8787", token: "")
            #expect(client.endpoint.port == 8787)
        }
        @Test func switchingServicesStopsOldStream() async throws {
            let store = ChatStore(service: MockService(delay: 10, step: 2))
            store.send("test")
            store.replace(with: [], model: "model")
            try await Task.sleep(for: .milliseconds(50))
            #expect(store.items.count == 1)
            #expect(store.current.messages.isEmpty)
            #expect(!store.active)
        }
    }
#endif
