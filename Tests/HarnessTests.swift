#if !SWIFT_PACKAGE
    import Foundation
    import Testing
    import UIKit
    @testable import ChatNest

    @MainActor struct HarnessTests {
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
