#if !SWIFT_PACKAGE
    import Testing
    import UIKit
    import AVFoundation
    @testable import ChatNest

    @MainActor
    struct ComposerTests {
        @Test func generalSettingsPersistWithoutChangingTheAccountOrModel() throws {
            let suite = "ChatNest.general.\(UUID().uuidString)"
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let model = Workspace(defaults: defaults)
            let account = model.preferences.value
            #expect(model.initialTab == .home)
            model.tab = .tools
            #expect(Workspace(defaults: defaults).initialTab == .tools)
            model.general.start = .kernel
            model.general.reasoning.remove("Ultra")
            model.general.visual = "简洁"
            model.general.haptics = true
            model.general.autocorrect = false
            model.general.predictions = false
            let loaded = Workspace(defaults: defaults)
            #expect(loaded.initialTab == .kernel)
            #expect(loaded.general == model.general)
            #expect(loaded.preferences.value == account)
            #expect(loaded.chatAccent == .black)
            loaded.general.start = .chat
            #expect(Workspace(defaults: defaults).initialTab == .home)
            loaded.general.start = .last
            #expect(Workspace(defaults: defaults).initialTab == .tools)
        }

        @Test func effortFollowsTheChatAccent() throws {
            let chat = ChatController(store: ChatStore())
            chat.workspace = Workspace(defaults: nil)
            chat.loadViewIfNeeded()
            let panel = chat.effort
            let track = try #require(panel.subviews.first { $0.accessibilityIdentifier == "effortTrack" } as? UIVisualEffectView)
            let fill = try #require(track.contentView.subviews.first)
            let fast = try #require(panel.subviews.first { $0.accessibilityIdentifier == "fast" } as? UIButton)
            for accent in ChatAccent.choices {
                chat.workspace.chatAccent = accent
                #expect(fill.backgroundColor == accent.send)
                #expect(fast.tintColor == accent.send)
            }
            track.accessibilityDecrement()
            #expect(panel.level == 1 && chat.store.effort == 1)
            #expect(track.accessibilityValue == panel.levelTitle)
            track.accessibilityIncrement()
            #expect(panel.level == 2 && chat.store.effort == 2)
        }

        @Test func fastModeSendsZeroAndRestoresThePreviousEffort() throws {
            let chat = ChatController(store: ChatStore())
            chat.workspace = Workspace(defaults: nil)
            chat.loadViewIfNeeded()
            let panel = chat.effort
            let fast = try #require(panel.subviews.first { $0.accessibilityIdentifier == "fast" } as? UIButton)
            let track = try #require(panel.subviews.first { $0.accessibilityIdentifier == "effortTrack" })
            var requests: [Int] = []
            chat.store.liveReply = { request in
                requests.append(request.effort)
                return ReplyStream { $0.finish() }
            }
            func send() {
                chat.store.send("测试")
                chat.store.stop()
            }
            track.accessibilityDecrement()
            for title in ["轻度", "中", "高", "极高", "最高"] {
                #expect(panel.levelTitle == title)
                send()
                track.accessibilityIncrement()
            }
            fast.sendActions(for: .touchUpInside)
            #expect(panel.isFast && panel.levelTitle == "快速")
            #expect(chat.composer.model.currentImage != nil)
            send()
            fast.sendActions(for: .touchUpInside)
            #expect(!panel.isFast && panel.levelTitle == "最高")
            #expect(chat.composer.model.currentImage == nil)
            send()
            #expect(requests == [1, 2, 3, 4, 5, 0, 5])
        }

        @Test func chatAccentIsLocalAndIndependentOfAppearance() throws {
            let suite = "ChatNest.accent.\(UUID().uuidString)"
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let model = Workspace(defaults: defaults)
            #expect(model.chatAccent == .black)
            #expect(Set(ChatAccent.choices.map(\.id)).count == 10)
            let bar = makeComposer()
            bar.reset("已有草稿", quote: "引用")
            for accent in ChatAccent.choices {
                model.chatAccent = accent
                model.theme = 2
                let restored = Workspace(defaults: defaults)
                #expect(restored.chatAccent == accent)
                #expect(restored.theme == 2)
                bar.chatAccent = restored.chatAccent
                #expect(bar.submit.backgroundColor == accent.send)
                #expect(bar.submit.tintColor == accent.buttonInk)
                #expect(bar.draftText == "已有草稿")
                #expect(bar.quote == "引用")
            }
            defaults.set("obsolete", forKey: "chatAccent")
            #expect(Workspace(defaults: defaults).chatAccent == .black)
        }

        @Test func imageShortcutKeepsDraftAndAttachment() {
            let composer = makeComposer()
            composer.reset("窗边的小猫", quote: "冬天")
            composer.file = ChatAttachment(name: "参考.jpg", photo: "sample")
            composer.prepareImagePrompt()
            composer.prepareImagePrompt()
            #expect(composer.draftText == "/画图 窗边的小猫")
            #expect(composer.quote == "冬天")
            #expect(composer.file?.name == "参考.jpg")
        }
        @Test func cloudAudioAndPreferenceIsolation() throws {
            for rate in [44100.0,48000.0] {
                let format = try #require(AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1))
                let encoder = try #require(PCMEncoder(format))
                let input = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024))
                input.frameLength = 1024
                for i in 0..<1024 { input.floatChannelData![0][i] = sin(Float(i) * 0.1) * 0.2 }
                let data = try #require(encoder.encode(input))
                #expect(abs(Double(data.count) - 1024 * 48000 / rate) < 110)
                #expect(data.contains { $0 != 0 })
            }
            var first = LocalPreferences()
            first.global = "跨设备偏好"
            first.memoryGuidance = "按需引用"
            first.notes = [SavedNote(text:"保留本地笔记")]
            let encoded = try JSONEncoder().encode(CloudValue(first))
            #expect(!String(decoding:encoded, as: UTF8.self).contains("保留本地笔记"))
            var second = LocalPreferences()
            second.notes = []
            try JSONDecoder().decode(CloudValue.self, from: encoded).merge(into: &second)
            #expect(second.notes.isEmpty)
            #expect(second.global == first.global && second.memoryGuidance == first.memoryGuidance)
        }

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
            #expect(bar.editor.text.contains("“\(text)” 草稿"))
            #expect(bar.draftText == "草稿")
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
            #expect(bar.preview.isHidden)
            #expect(bar.editor.text.hasSuffix("“引用” 待发送"))
            #expect(bar.bounds.height == 92)
            bar.textViewDidEndEditing(bar.editor)
            #expect(edits == ["待发送"])
            #expect(bar.expanded)
            bar.reset("")
            #expect(bar.preview.isHidden)
            #expect(bar.bounds.height == Nest.compact)
            #expect(edits.count == 1)
        }

        @Test func dictationKeepsAttachmentAndQuote() {
            let bar = makeComposer()
            var draft = ""
            bar.onEdit = { draft = $0 }
            bar.reset("上文", quote: "引用🌙")
            bar.file = ChatAttachment(name: "memo.txt", text: "附件")
            bar.appendDictation("口述内容。")
            #expect(draft == "上文 口述内容。")
            #expect(bar.quote == "引用🌙")
            #expect(bar.file?.text == "附件")
        }

        @Test func waveformScrollsContinuouslyAcrossSampleBoundaries() {
            var wave = WaveformHistory(start: 0)
            wave.record(0.9, at: 0.02)
            wave.record(0.2, at: 0.12)
            wave.record(0.6, at: 0.25)
            #expect(wave.level(at: 0) == 0.9)
            #expect(wave.level(at: 1) == 0.6)
            #expect(wave.level(at: 2) == 0)
            for fps in [60, 120] {
                for frame in 0...fps {
                    let t = Double(frame) / Double(fps)
                    let p = wave.position(at: t)
                    let shift = CGFloat(p.index) * WaveformHistory.pitch + p.offset
                    #expect(abs(shift - 30 * t) < 0.001)
                }
            }
            wave.record(0.3, at: 19.3)
            #expect(wave.level(at: 96) == 0.3)
            #expect(wave.level(at: 0) == 0)
        }

        @Test func dictationPreviewIsTransient() {
            let bar = makeComposer()
            bar.reset("")
            let recording = DictationSession()
            bar.showDictation(recording)
            #expect(bar.bounds.height == 46)
            recording.preview?("临时文字")
            #expect(bar.bounds.height == 92)
            #expect(bar.draftText.isEmpty)
            bar.showDictation(nil)
            #expect(bar.bounds.height == 46)
            #expect(bar.draftText.isEmpty)
            bar.reset("已有草稿", quote: "引文")
            bar.showDictation(recording)
            recording.preview?("不要存下来")
            bar.showDictation(nil)
            #expect(bar.draftText == "已有草稿")
            #expect(bar.quote == "引文")
        }

        @Test func inlineQuoteIsAtomic() {
            let bar = makeComposer()
            bar.reset("续写", quote: "👩🏻‍💻\n原话")
            let end = bar.editor.attributedText.length - 2
            #expect(bar.draftText == "续写")
            #expect(!bar.textView(bar.editor, shouldChangeTextIn: NSRange(location: end - 1, length: 1), replacementText: ""))
            #expect(bar.quote == nil && bar.editor.text == "续写")
            bar.reset("", quote: "只有引文")
            #expect(!bar.submit.isHidden && bar.draftText.isEmpty)
        }

        @Test func sendArrowKeepsItsColorDuringPinyinComposition() throws {
            for style in [UIUserInterfaceStyle.light, .dark] {
                for accent in ChatAccent.choices {
                    let bar = makeComposer()
                    bar.overrideUserInterfaceStyle = style
                    bar.chatAccent = accent
                    func buttonImage() throws -> Data {
                        bar.layoutIfNeeded()
                        let image = UIGraphicsImageRenderer(bounds: bar.submit.bounds).image { context in
                            bar.submit.layer.render(in: context.cgContext)
                        }
                        return try #require(image.pngData())
                    }

                    bar.reset("花")
                    let committed = try buttonImage()
                    bar.reset("")
                    bar.editor.setMarkedText("hua", selectedRange: NSRange(location: 3, length: 0))
                    bar.textViewDidChange(bar.editor)
                    try #require(bar.editor.markedTextRange != nil)
                    #expect(!bar.submit.isHidden && !bar.submit.isEnabled)
                    let composing = try buttonImage()
                    #expect(composing == committed)
                    bar.generating = true
                    #expect(bar.submit.isEnabled && bar.submit.accessibilityIdentifier == "stop")
                    bar.generating = false
                    bar.editor.insertText("花")
                    bar.textViewDidChange(bar.editor)
                    #expect(bar.submit.isEnabled)
                    #expect(bar.draftText == "花")
                }
            }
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
