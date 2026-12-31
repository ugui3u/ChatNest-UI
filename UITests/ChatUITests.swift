import XCTest

final class ChatUITests: XCTestCase {
    private var app: XCUIApplication!
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }
    private func launch(_ fixture: String = "", dark: Bool = false, slow: Bool = false, delayedMeter: Bool = false) {
        app = XCUIApplication()
        app.launchArguments = ["-ui-test", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        if slow { app.launchArguments.append("-slow-first-token") }
        if delayedMeter { app.launchArguments.append("-delayed-meter") }
        if dark { app.launchArguments.append("-dark") }
        app.launchEnvironment["NEST_FIXTURE"] = fixture
        app.launch()
        XCTAssertTrue(app.buttons["drawer"].waitForExistence(timeout: 5))
    }
    private var editor: XCUIElement { app.textViews["editor"] }
    private var keyboard: XCUIElement { app.keyboards.firstMatch }

    private func keyboardTop() throws -> CGFloat {
        let value = try XCTUnwrap(app.buttons["attach"].value as? String)
        let top = CGFloat(try XCTUnwrap(Double(value)))
        XCTAssertGreaterThan(top, 0)
        XCTAssertLessThanOrEqual(top, keyboard.frame.minY + 1)
        return top
    }

    private func focus() {
        editor.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 4), "Enable the Simulator software keyboard")
        XCTAssertTrue(app.buttons["model"].waitForExistence(timeout: 3))
    }
    private func shot(_ name: String) {
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = "NestShot-" + name
        image.lifetime = .keepAlways
        add(image)
    }
    private func disappears(_ element: XCUIElement) {
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 5), .completed)
    }

    func testUsageNavigation() {
        launch()
        XCTAssertTrue(app.staticTexts["greetingPrompt"].waitForExistence(timeout: 4))
        XCTAssertFalse(app.buttons["tab4"].exists)
        app.buttons["tab2"].tap()
        let tile = app.buttons["tool-用量"]
        app.swipeUp()
        XCTAssertTrue(tile.waitForExistence(timeout: 3))
        XCTAssertEqual(tile.frame.midY, app.buttons["tool-站点"].frame.midY, accuracy: 2)
        XCTAssertGreaterThan(tile.frame.midX, app.buttons["tool-站点"].frame.midX)
        shot("usageCard")
        tile.tap()
        XCTAssertTrue(app.staticTexts["连接小窝后查看用量"].waitForExistence(timeout: 3))
        app.buttons["closeUsage"].tap()
        XCTAssertTrue(tile.waitForExistence(timeout: 3))
        app.buttons["tab0"].tap()
        XCTAssertTrue(app.textViews["editor"].waitForExistence(timeout: 3))
    }

    func testSearchProgress() {
        launch()
        focus()
        editor.typeText("/search-demo")
        app.buttons["send"].tap()
        let sites = app.buttons["searchSites"].firstMatch
        XCTAssertTrue(sites.waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 1.0)
        shot("searchLive")
        let time = app.buttons["searchTime"].firstMatch
        XCTAssertTrue(time.waitForExistence(timeout: 9))
        Thread.sleep(forTimeInterval: 1.2)
        shot("searchFlow")
        XCTAssertTrue(app.buttons["复制"].firstMatch.waitForExistence(timeout: 10))
        shot("searchFinal")
        time.tap()
        XCTAssertTrue(sites.waitForExistence(timeout: 3))
        sites.tap()
        let more = app.buttons["moreSites"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 3))
        shot("searchCompact")
        more.tap()
        XCTAssertTrue(app.buttons["折叠显示"].waitForExistence(timeout: 3))
        shot("searchAll")
        more.tap()
        sites.tap()
        time.tap()
        disappears(sites)
    }

    func testMarkdownTables() {
        launch("表格预览", dark: true)
        let tables = app.scrollViews.matching(identifier: "markdownTable")
        let wide = tables.element(boundBy: 1)
        XCTAssertTrue(wide.waitForExistence(timeout: 5))
        XCTAssertEqual(tables.count, 2)
        let end = wide.textViews.matching(NSPredicate(format: "value == %@", "出行建议")).firstMatch
        shot("tableDark")
        wide.swipeLeft()
        XCTAssertTrue(end.waitForExistence(timeout: 3))
        XCTAssertTrue(end.isHittable)
        shot("tableEnd")
        wide.swipeRight()
        XCTAssertFalse(app.buttons["newChat"].isHittable)
        XCTAssertTrue(app.buttons["drawer"].isHittable)
    }

    func testReferenceStates() throws {
        launch("夜空笔记")
        let list = app.scrollViews["conversation"]
        list.swipeDown()
        XCTAssertTrue(app.buttons["jump"].waitForExistence(timeout: 4))
        shot("history")
        app.buttons["jump"].tap()
        disappears(app.buttons["jump"])
        app.buttons["drawer"].tap()
        XCTAssertTrue(app.buttons["newChat"].waitForExistence(timeout: 3))
        shot("drawer")
        app.buttons["thread-引用示例"].tap()
        disappears(app.buttons["newChat"])
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label CONTAINS %@", "” 接下来呢？")).firstMatch.waitForExistence(timeout: 3))
        shot("quote")
        focus()
        let top = try keyboardTop()
        app.buttons["model"].tap()
        XCTAssertTrue(app.buttons["models"].waitForExistence(timeout: 3))
        shot("effort")
        if abs(top - 503) > 4 { shot("effortMismatch") }
    }

    func testDictationCancelLayout() {
        launch("雨天散步")
        focus()
        let before = editor.frame
        app.buttons["mic"].tap()
        let cancel = app.buttons["dictationCancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 3))
        XCTAssertTrue(keyboard.exists)
        XCTAssertEqual(cancel.frame.maxY, app.buttons["dictationSend"].frame.maxY, accuracy: 1)
        XCTAssertEqual(cancel.frame.minX, 12, accuracy: 1)
        shot("waveListening")
        cancel.tap()
        XCTAssertTrue(app.buttons["model"].waitForExistence(timeout: 3))
        XCTAssertTrue(keyboard.exists)
        XCTAssertEqual(editor.frame.minY, before.minY, accuracy: 1)
        shot("waveCancelled")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.35)).tap()
        disappears(keyboard)
        XCTAssertFalse(app.buttons["model"].exists)
        XCTAssertEqual(app.buttons["attach"].frame.minX, 21, accuracy: 1)
        shot("waveDismissed")
    }

    // A static row of dots can pass all button tests. Follow the tallest simulated
    // peak above the dots, excluding both control groups and the keyboard.
    private func peakX(in band: CGRect) throws -> CGFloat {
        let screen = XCUIScreen.main.screenshot().image
        let scaled = band.applying(CGAffineTransform(scaleX: screen.scale, y: screen.scale))
        let row = try XCTUnwrap(screen.cgImage?.cropping(to: scaled))
        let width = row.width
        var pixels = [UInt8](repeating: 255, count: width)
        pixels.withUnsafeMutableBytes { raw in
            let context = CGContext(data: raw.baseAddress, width: width, height: 1,
                                    bitsPerComponent: 8, bytesPerRow: width,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)
            context?.draw(row, in: CGRect(x: 0, y: 0, width: width, height: 1))
        }
        return CGFloat(try XCTUnwrap(pixels.firstIndex { $0 < 221 })) / screen.scale
    }

    func testListeningMotion() throws {
        launch(delayedMeter: true)
        focus()
        app.buttons["mic"].tap()
        let cancel = app.buttons["dictationCancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 3))
        let band = CGRect(x: cancel.frame.maxX + 5, y: cancel.frame.midY - 11,
                          width: app.buttons["dictationStop"].frame.minX - cancel.frame.maxX - 10, height: 2)
        let start = try peakX(in: band)
        let time = ProcessInfo.processInfo.systemUptime
        Thread.sleep(forTimeInterval: 3.2)
        let end = try peakX(in: band)
        let elapsed = ProcessInfo.processInfo.systemUptime - time
        XCTAssertEqual((start - end) / elapsed, 30, accuracy: 3)
        cancel.tap()
        XCTAssertTrue(app.buttons["mic"].waitForExistence(timeout: 3))
    }

    func testCompactDictation() {
        launch()
        let bar = editor.frame
        app.buttons["mic"].tap()
        let cancel = app.buttons["dictationCancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 3))
        XCTAssertEqual(cancel.frame.midY, bar.midY, accuracy: 2)
        XCTAssertFalse(keyboard.exists)
        XCTAssertTrue(app.buttons["tab1"].isHittable)
        shot("inlineMic")
        cancel.tap()
        XCTAssertTrue(app.buttons["mic"].waitForExistence(timeout: 3))
        XCTAssertFalse(keyboard.exists)
        app.buttons["mic"].tap()
        app.buttons["dictationSend"].tap()
        disappears(cancel)
        XCTAssertTrue(app.staticTexts["今天天气怎么样？"].waitForExistence(timeout: 3))
    }

    func testDictationDraftControls() {
        launch("雨天散步")
        ask(app.textViews["replyBody"].firstMatch)
        editor.typeText("draft")
        let before = editor.value as? String
        app.buttons["mic"].tap()
        XCTAssertTrue(app.buttons["dictationCancel"].waitForExistence(timeout: 3))
        XCTAssertTrue(keyboard.exists)
        XCTAssertTrue(app.staticTexts["dictationPreview"].label.hasSuffix("draft 今天天气"))
        shot("inlineQuoteMic")
        app.buttons["dictationCancel"].tap()
        disappears(app.buttons["dictationCancel"])
        XCTAssertEqual(editor.value as? String, before)
        app.buttons["mic"].tap()
        XCTAssertTrue(app.buttons["dictationStop"].waitForExistence(timeout: 3))
        app.buttons["dictationStop"].tap()
        // Capture after the button cross-fade, before the simulated final result.
        Thread.sleep(forTimeInterval: 0.22)
        shot("transcribing")
        disappears(app.buttons["dictationCancel"])
        XCTAssertTrue(keyboard.waitForExistence(timeout: 4))
        XCTAssertEqual(editor.value as? String, (before ?? "") + " 今天天气怎么样？")
        XCTAssertTrue(app.buttons["send"].isHittable)
        XCTAssertFalse(app.buttons["stop"].exists)
        shot("dictationDraft")
    }

    func testKernelDictation() {
        launch(dark: true)
        app.buttons["tab1"].tap()
        let action = app.buttons["extraSubmit"]
        XCTAssertTrue(action.waitForExistence(timeout: 3))
        action.tap()
        let use = app.buttons["dictationStop"]
        XCTAssertTrue(use.waitForExistence(timeout: 3))
        shot("kernelMic")
        use.tap()
        disappears(use)
        let field = app.descendants(matching: .any)["kernelInput"].firstMatch
        XCTAssertEqual(field.value as? String, "今天天气怎么样？")
        XCTAssertEqual(action.label, "发送")
    }

    func testNightWelcomeAndDrawer() {
        launch(dark: true)
        let title = app.staticTexts["greeting"]
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        XCTAssertTrue(title.label.contains("莺"))
        XCTAssertFalse(app.staticTexts["今晚能看到哪些星星？"].exists)
        shot("nightHome")
        app.buttons["drawer"].tap()
        app.buttons["thread-引用示例"].tap()
        disappears(app.buttons["newChat"])
        app.buttons["drawer"].tap()
        XCTAssertTrue(app.buttons["newChat"].waitForExistence(timeout: 3))
        shot("nightDrawer")
    }

    func testDarkAndMultiline() throws {
        launch(dark: true)
        XCTAssertLessThanOrEqual(app.buttons["tab0"].frame.maxY, app.frame.maxY)
        shot("emptyDark")
        focus()
        shot("focusDark")
        if abs(try keyboardTop() - 503) > 4 { shot("focusDarkMismatch") }
        let first = editor.frame
        XCTAssertFalse(app.buttons["send"].exists)
        editor.typeText("one\ntwo\nthree\nfour")
        XCTAssertTrue(app.buttons["send"].waitForExistence(timeout: 3))
        XCTAssertGreaterThan(editor.frame.height - first.height, 50)
        XCTAssertEqual(editor.frame.maxY, first.maxY, accuracy: 3)
        XCTAssertEqual(try keyboardTop() - app.buttons["attach"].frame.maxY, 13, accuracy: 4)
        editor.typeText("\n5\n6\n7\n8\n9")
        XCTAssertLessThanOrEqual(editor.frame.height, 146)
        shot("multiline")
        app.buttons["send"].tap()
        XCTAssertTrue(app.buttons["stop"].waitForExistence(timeout: 3))
        app.buttons["stop"].tap()
        disappears(app.buttons["stop"])
        XCTAssertFalse(keyboard.exists)
    }

    func testErrorAndRetry() {
        launch()
        focus()
        editor.typeText("/error")
        app.buttons["send"].tap()
        XCTAssertTrue(app.buttons["retry"].waitForExistence(timeout: 5))
        app.buttons["retry"].tap()
        // The mock fails after 900 ms, before the first one-second polling tick.
        XCTAssertTrue(app.buttons["stop"].exists)
        XCTAssertTrue(app.buttons["retry"].waitForExistence(timeout: 5))
    }

    private func drawerDrag(_ x: CGFloat, _ end: CGFloat, at y: CGFloat, hold: TimeInterval = 0) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: end, dy: y))
        from.press(forDuration: 0.035, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: hold)
    }

    func testDrawerTopEdge() {
        for dark in [false, true] {
            launch("drawerScroll", dark: dark)
            app.buttons["drawer"].tap()
            let create = app.buttons["newChat"]
            XCTAssertTrue(create.waitForExistence(timeout: 3))
            let title = app.buttons["thread-旅行笔记 · 第4天"]
            let startY = title.frame.midY
            let footer = create.frame
            if !dark { shot("drawerRest") }
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.53, dy: 0.8))
            let to = from.withOffset(CGVector(dx: 0, dy: 6 - startY))
            from.press(forDuration: 0.04, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.3)
            XCTAssertLessThan(title.frame.midY, 60)
            XCTAssertEqual(create.frame, footer)
            shot(dark ? "drawerDark" : "drawerTop")
            let overlap = from.withOffset(CGVector(dx: 0, dy: -42))
            from.press(forDuration: 0.04, thenDragTo: overlap, withVelocity: .slow, thenHoldForDuration: 0.3)
            shot(dark ? "drawerDarkOverlap" : "drawerOverlap")
            app.buttons["thread-旅行笔记 · 第6天"].tap()
            disappears(create)
            XCTAssertTrue(app.descendants(matching: .any)["今天的行程 6"].waitForExistence(timeout: 3))
        }
    }

    func testDrawerSlowReveal() {
        launch("引用示例")
        let newChat = app.buttons["newChat"]
        XCTAssertTrue(app.buttons["更多操作"].firstMatch.waitForExistence(timeout: 3))
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.65))
        start.press(forDuration: 0.04, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.385, dy: 0.65)),
                    withVelocity: XCUIGestureVelocity(rawValue: 120), thenHoldForDuration: 0.4)
        XCTAssertFalse(newChat.exists)
        start.press(forDuration: 0.04, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.90, dy: 0.65)),
                    withVelocity: XCUIGestureVelocity(rawValue: 75), thenHoldForDuration: 0.15)
        XCTAssertTrue(newChat.waitForExistence(timeout: 3))
        shot("slowFull")
        drawerDrag(0.68, 0.12, at: 0.52)
        disappears(newChat)
        XCTAssertTrue(editor.isHittable)
    }

    func testDrawerAcrossScreen() {
        launch("雨天散步")
        let newChat = app.buttons["newChat"]
        let body = app.textViews["replyBody"].firstMatch
        XCTAssertTrue(body.waitForExistence(timeout: 3))
        let y = body.frame.midY / app.frame.height
        drawerDrag(0.41, 0.92, at: y)
        XCTAssertTrue(newChat.waitForExistence(timeout: 3))
        shot("fullDrawer")
        drawerDrag(0.81, 0.09, at: 0.58)
        disappears(newChat)
        drawerDrag(0.76, 0.97, at: 0.52)
        XCTAssertTrue(newChat.waitForExistence(timeout: 3))
        newChat.tap()
        XCTAssertTrue(app.staticTexts["greetingPrompt"].waitForExistence(timeout: 3))
        drawerDrag(0.48, 0.60, at: 0.61, hold: 0.25)
        XCTAssertFalse(newChat.exists)
        XCTAssertTrue(editor.isHittable)
        drawerDrag(0.50, 0.90, at: 0.47)
        XCTAssertTrue(newChat.waitForExistence(timeout: 3))
    }

    func testEdgeOpenSelectAndNew() {
        launch()
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.003, dy: 0.45))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.45)))
        let title = app.buttons["thread-周末观星"]
        XCTAssertTrue(title.waitForExistence(timeout: 4))
        title.tap()
        XCTAssertTrue(app.descendants(matching: .any)["第一次看星星，该做哪些准备？"].waitForExistence(timeout: 4))
        app.buttons["drawer"].tap()
        app.buttons["newChat"].tap()
        XCTAssertTrue(app.staticTexts["greetingPrompt"].waitForExistence(timeout: 4))
    }

    func testEmptyDismissReturnsToCompactBar() {
        launch()
        focus()
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.29))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.96)))
        disappears(keyboard)
        XCTAssertFalse(app.buttons["model"].exists)
        XCTAssertFalse(app.buttons["send"].exists)
    }

    func testEdgeShowsFreshDraft() {
        launch()
        focus()
        editor.typeText("draft")
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.003, dy: 0.32))
        edge.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.32)))
        XCTAssertTrue(app.buttons["thread-新聊天"].waitForExistence(timeout: 4))
    }

    func testKeyboardWhileReadingHistory() throws {
        launch("长文阅读")
        let list = app.scrollViews["conversation"]
        let jump = app.buttons["jump"]
        list.swipeDown()
        XCTAssertTrue(jump.waitForExistence(timeout: 4))
        let body = app.textViews["replyBody"].firstMatch
        let offset = body.frame.minY
        shot("reading")
        focus()
        shot("readingUp")
        XCTAssertEqual(body.frame.minY, offset, accuracy: 2)
        XCTAssertEqual(editor.frame.minY - jump.frame.maxY, 28, accuracy: 2)
        XCTAssertEqual(try keyboardTop() - editor.frame.minY, 90, accuracy: 2)
        jump.tap()
        disappears(jump)
        let last = app.buttons["更多操作"].firstMatch
        XCTAssertTrue(last.isHittable)
        XCTAssertGreaterThan(last.frame.midY, editor.frame.minY - 130)
        XCTAssertLessThan(last.frame.maxY, editor.frame.minY - 14)
        shot("atEnd")
    }

    func testFocusKeepsLastReplyAboveComposer() {
        launch("夜空笔记")
        let last = app.buttons["更多操作"].firstMatch
        XCTAssertTrue(last.waitForExistence(timeout: 4))
        for index in 1...2 {
            focus()
            shot("bottomFocus" + String(index))
            XCTAssertFalse(app.buttons["jump"].exists)
            XCTAssertTrue(last.isHittable)
            XCTAssertGreaterThan(last.frame.midY, editor.frame.minY - 130)
            XCTAssertLessThan(last.frame.maxY, editor.frame.minY - 14)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.32)).tap()
            disappears(keyboard)
        }
    }

    func testInteractiveDismissAndDraft() {
        launch("夜空笔记")
        focus()
        editor.typeText("draft")
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.29))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.96)))
        disappears(keyboard)
        XCTAssertEqual(editor.value as? String, "draft")
        XCTAssertTrue(app.buttons["send"].exists)
    }

    func testReadDuringStreamingAndReturnToEnd() {
        launch("夜空笔记")
        focus()
        editor.typeText("/long")
        app.buttons["send"].tap()
        let stop = app.buttons["stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 4))
        let list = app.scrollViews["conversation"]
        list.swipeDown()
        let jump = app.buttons["jump"]
        XCTAssertTrue(jump.waitForExistence(timeout: 4))
        let stays = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: jump)
        stays.isInverted = true
        wait(for: [stays], timeout: 1.5)
        XCTAssertTrue(stop.exists)
        jump.tap()
        disappears(jump)
        stop.tap()
        disappears(stop)
    }

    func testAttachmentMenu() {
        launch("引用示例")
        app.buttons["attach"].tap()
        let actions = ["相机", "照片", "文件", "插件"].map { app.buttons[$0] }
        XCTAssertTrue(actions[3].waitForExistence(timeout: 3))
        for (first, second) in zip(actions, actions.dropFirst()) {
            XCTAssertEqual(second.frame.midY - first.frame.midY, 68, accuracy: 1)
        }
        shot("attachment")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.38)).tap()
        disappears(actions[0])
        launch(dark: true)
        focus()
        editor.typeText("Test")
        app.buttons["attach"].tap()
        XCTAssertTrue(app.buttons["文件"].waitForExistence(timeout: 3))
        XCTAssertTrue(keyboard.exists)
        XCTAssertEqual(app.buttons["插件"].frame.maxY, app.buttons["attach"].frame.maxY - 11, accuracy: 2)
        shot("attachmentDark")
        app.buttons["文件"].tap()
        XCTAssertTrue(app.alerts["文件"].waitForExistence(timeout: 3))
        app.alerts.buttons["好"].tap()
        disappears(app.alerts.firstMatch)
        XCTAssertEqual(editor.value as? String, "Test")
    }

    func testStreamAndHistoryPreviews() {
        launch()
        focus()
        editor.typeText("Hello")
        app.buttons["send"].tap()
        XCTAssertTrue(app.buttons["stop"].waitForExistence(timeout: 3))
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "带上星图")).firstMatch.waitForExistence(
                timeout: 6))
        shot("stream")
        app.buttons["stop"].tap()
        disappears(app.buttons["stop"])
        app.buttons["drawer"].tap()
        let profile = app.buttons["thread-周末观星"]
        XCTAssertTrue(profile.waitForExistence(timeout: 4))
        profile.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["查看详细信息"].waitForExistence(timeout: 3))
        shot("profile")
        let outside = app.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.93))
        outside.tap()
        disappears(app.buttons["查看详细信息"])
        let thread = app.buttons["thread-引用示例"]
        thread.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["重命名"].waitForExistence(timeout: 3))
        shot("preview")
        outside.tap()
        disappears(app.buttons["重命名"])
        XCTAssertTrue(app.buttons["thread-Hello"].exists)
    }

    func testCancelDeleteFromPreview() {
        launch("引用示例")
        app.buttons["drawer"].tap()
        let row = app.buttons["thread-引用示例"]
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        row.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["删除"].waitForExistence(timeout: 3))
        app.buttons["删除"].tap()
        XCTAssertTrue(app.alerts["删除这条聊天？"].waitForExistence(timeout: 3))
        app.alerts.buttons["取消"].tap()
        disappears(app.alerts.firstMatch)
        XCTAssertTrue(row.exists)
    }

    func testPinAndReopenAfterNewChat() {
        launch()
        app.buttons["drawer"].tap()
        let row = app.buttons["thread-引用示例"]
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        let originalY = row.frame.minY
        row.press(forDuration: 1)
        app.buttons["置顶"].tap()
        XCTAssertLessThan(row.frame.minY, originalY)
        app.buttons["newChat"].tap()
        disappears(app.buttons["newChat"])
        app.buttons["drawer"].tap()
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        XCTAssertLessThan(row.frame.minY, originalY)
        row.tap()
        disappears(app.buttons["newChat"])
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label CONTAINS %@", "” 接下来呢？")).firstMatch.waitForExistence(timeout: 4))
    }

    func testPromptFullScreenKeyboard() {
        launch("projectUI")
        app.buttons["tab2"].tap()
        app.buttons["tool-项目"].tap()
        let project = app.buttons["openProject-fixture-2"]
        XCTAssertTrue(project.waitForExistence(timeout: 5))
        project.tap()
        let menu = app.buttons["项目选项"]
        XCTAssertTrue(menu.waitForExistence(timeout: 4))
        menu.tap()
        app.buttons["编辑指令"].tap()
        let prompt = app.textViews["项目指令"]
        let title = app.staticTexts["指令"].firstMatch
        XCTAssertTrue(prompt.waitForExistence(timeout: 4))
        let height = app.frame.height
        func drag(_ from: Double, _ to: Double) {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from)).press(forDuration: 0.08,
                thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to)),
                withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        XCTAssertTrue(keyboard.waitForExistence(timeout: 3))
        XCTAssertLessThan(title.frame.midY / height, 0.25)
        shot("initialKeyboard")
        XCTAssertLessThanOrEqual(app.buttons["保存"].firstMatch.frame.maxY, keyboard.frame.minY)
        let original = prompt.value as? String
        prompt.typeText("Start")
        XCTAssertEqual(prompt.value as? String, (original ?? "") + "Start")
        drag((title.frame.midY - 30) / height, 0.54)
        disappears(keyboard)
        XCTAssertTrue(title.exists)
        XCTAssertGreaterThan(title.frame.midY / height, 0.50)
        shot("collapsed")
        drag((title.frame.midY - 30) / height, 0.11)
        XCTAssertLessThan(title.frame.midY / height, 0.25)
        XCTAssertFalse(keyboard.exists)
        shot("expandedReading")
        // Compare only the central text area, excluding the keyboard, buttons and scroll indicator.
        func visibleLines() -> Data? {
            let image = prompt.screenshot().image
            guard let cg = image.cgImage else { return nil }
            let rect = CGRect(x: CGFloat(cg.width) * 0.15, y: CGFloat(cg.height) * 0.30,
                              width: CGFloat(cg.width) * 0.70, height: CGFloat(cg.height) * 0.25)
            return cg.cropping(to: rect).flatMap { UIImage(cgImage: $0).pngData() }
        }
        let end = visibleLines()
        drag(0.30, 0.76)
        XCTAssertFalse(keyboard.exists)
        XCTAssertLessThan(title.frame.midY / height, 0.25)
        let earlier = visibleLines()
        XCTAssertNotEqual(end, earlier)
        shot("scrollEarlier")
        drag(0.77, 0.28)
        XCTAssertFalse(keyboard.exists)
        XCTAssertNotEqual(visibleLines(), earlier)
        shot("scrollLater")
        prompt.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.58)).tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 3))
        prompt.typeText("Edit")
        XCTAssertTrue((prompt.value as? String)?.contains("Edit") == true)
        shot("typing")
        let edited = prompt.value as? String
        app.buttons["保存"].firstMatch.tap()
        menu.tap()
        app.buttons["编辑指令"].tap()
        XCTAssertTrue(prompt.waitForExistence(timeout: 4))
        XCTAssertEqual(prompt.value as? String, edited)
        XCTAssertTrue(keyboard.waitForExistence(timeout: 3))
    }

    func testPromptResize() throws {
        launch("projectUI")
        app.buttons["tab2"].tap()
        app.buttons["tool-项目"].tap()
        let project = app.buttons["openProject-fixture-2"]
        XCTAssertTrue(project.waitForExistence(timeout:5))
        project.tap()
        let menu = app.buttons["项目选项"]
        XCTAssertTrue(menu.waitForExistence(timeout:4))
        let prompt = app.textViews["项目指令"]
        let title = app.staticTexts["指令"].firstMatch
        func openPrompt() {
            menu.tap()
            app.buttons["编辑指令"].tap()
            XCTAssertTrue(prompt.waitForExistence(timeout:4))
        }
        func drag(_ start: Double, _ end: Double) {
            app.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:start)).press(forDuration:0.07,
                thenDragTo:app.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:end)),withVelocity:.slow,thenHoldForDuration:0.2)
        }
        // The text view may still be accessible even when all of its text is off screen.
        // Sample the body and the narrow strip below Save in the actual displayed view.
        func check(_ name: String) throws {
            shot(name)
            let frame = prompt.frame
            XCTAssertEqual(frame.minY, title.frame.midY - 38, accuracy: 5)
            let image = try XCTUnwrap(prompt.screenshot().image.cgImage)
            let scale = CGFloat(image.height) / frame.height
            func darkPixels(_ y: CGFloat, height: CGFloat) throws -> Int {
                let strip = CGRect(x: 48, y: y, width: frame.width - 96, height: height)
                let sample = try XCTUnwrap(image.cropping(to: strip.applying(.init(scaleX: scale, y: scale))))
                var bytes = [UInt8](repeating: 255, count: sample.width * sample.height)
                try bytes.withUnsafeMutableBytes { buffer in
                    let context = try XCTUnwrap(CGContext(data: buffer.baseAddress, width: sample.width,
                        height: sample.height, bitsPerComponent: 8, bytesPerRow: sample.width,
                        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
                    context.draw(sample, in: CGRect(x: 0, y: 0, width: sample.width, height: sample.height))
                }
                return bytes.filter { $0 < 115 }.count
            }
            XCTAssertGreaterThan(try darkPixels(150, height: 85), 100, "Blank editor in \(name)")
            let belowSave = app.buttons["保存"].firstMatch.frame.maxY - frame.minY + 2
            let stripHeight = min(22, frame.height - belowSave - 3)
            XCTAssertGreaterThan(stripHeight, 0)
            XCTAssertLessThan(try darkPixels(belowSave, height: stripHeight), 20, "Missing bottom fade in \(name)")
        }
        openPrompt()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 3))
        try check("open")
        prompt.typeText("Sample. ")
        try check("keyboard")
        drag(0.4,0.92)
        disappears(keyboard)
        let half = title.frame.midY / app.frame.height
        XCTAssertGreaterThan(half, 0.5)
        try check("dismissed")
        let edited = try XCTUnwrap(prompt.value as? String)
        XCTAssertTrue(edited.contains("Sample."))
        app.buttons["保存"].firstMatch.tap()
        openPrompt()
        XCTAssertEqual(prompt.value as? String, edited)
        XCTAssertTrue(keyboard.waitForExistence(timeout: 3))
        try check("reopen")
        drag(0.4,0.92)
        disappears(keyboard)
        drag(half-0.035,0.1)
        XCTAssertLessThan(title.frame.midY / app.frame.height, 0.25)
        try check("large")
        drag(title.frame.midY/app.frame.height-0.036,half-0.035)
        XCTAssertEqual(title.frame.midY / app.frame.height, half, accuracy: 0.04)
        try check("small")
    }

    func testHubReturnFromContent() {
        launch("projectUI")
        app.buttons["tab2"].tap()
        let tool = app.buttons["tool-项目"]
        tool.tap()
        let row = app.buttons["openProject-fixture-3"]
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        shot("list")
        drawerDrag(0.43, 0.57, at: 0.64, hold: 0.3)
        XCTAssertTrue(row.isHittable)
        row.tap()
        let empty = app.staticTexts["暂无聊天"]
        XCTAssertTrue(empty.waitForExistence(timeout: 4))
        shot("empty")
        XCTAssertEqual(empty.frame.midX, app.frame.midX, accuracy: 2)
        XCTAssertEqual(empty.frame.midY, app.frame.midY, accuracy: 26)
        app.swipeUp()
        XCTAssertTrue(empty.isHittable)
        drawerDrag(0.40, 0.96, at: 0.50)
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        drawerDrag(0.38, 0.92, at: 0.40)
        XCTAssertTrue(tool.waitForExistence(timeout: 4) && tool.isHittable)
        app.buttons["tool-资料空间"].tap()
        XCTAssertTrue(app.buttons["推荐"].waitForExistence(timeout: 4))
        shot("library")
        drawerDrag(0.32, 0.89, at: 0.26)
        XCTAssertTrue(tool.waitForExistence(timeout: 4) && tool.isHittable)
        shot("returned")
    }

    func testProjectListControlsOnReturn() {
        openWritingProject()
        let row = app.buttons["openProject-fixture-3"]
        let tabs = app.buttons["hubTab2"]
        let search = app.textFields["hubSearch"]
        let back = app.buttons["返回"].firstMatch
        let add = app.buttons["createProject"]
        let prompt = app.buttons["newProjectPrompt"]
        drawerDrag(0.26, 0.48, at: 0.48, hold: 0.35)
        XCTAssertTrue(prompt.wait(for: \.isHittable, toEqual: true, timeout: 1))
        XCTAssertTrue(tabs.isHittable)
        XCTAssertTrue(back.isHittable)
        XCTAssertFalse(search.exists)
        drawerDrag(0.25, 0.95, at: 0.55)
        XCTAssertTrue(add.wait(for: \.isHittable, toEqual: true, timeout: 1))
        XCTAssertTrue(row.isHittable && back.isHittable)
        XCTAssertTrue(tabs.isHittable && search.isHittable)
        XCTAssertFalse(prompt.exists)
        shot("swipeReturn")
        row.tap()
        back.tap()
        XCTAssertTrue(add.wait(for: \.isHittable, toEqual: true, timeout: 1))
        XCTAssertTrue(row.isHittable && back.isHittable)
        XCTAssertTrue(tabs.isHittable && search.isHittable)
        XCTAssertEqual(app.buttons.matching(identifier: "hubTab2").count, 1)
        shot("projectsAgain")
        search.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 3))
    }

    func testHubEmptyCenter() {
        launch("projects")
        let title = app.staticTexts["greeting"]
        let line = app.staticTexts["greetingPrompt"]
        XCTAssertTrue(title.waitForExistence(timeout: 4))
        shot("home")
        XCTAssertEqual(title.frame.midX, app.frame.midX, accuracy: 2)
        XCTAssertEqual(title.frame.union(line.frame).midY, app.frame.midY, accuracy: 2)
        app.buttons["tab2"].tap()
        app.buttons["tool-项目"].tap()
        let hint = app.staticTexts["点右上角的加号新建项目"]
        let empty = app.staticTexts["暂无项目"]
        XCTAssertTrue(empty.waitForExistence(timeout: 4))
        let position = empty.frame
        let caption = hint.frame
        XCTAssertEqual(position.midX, app.frame.midX, accuracy: 2)
        XCTAssertEqual(position.midY, app.frame.midY, accuracy: 16)
        XCTAssertTrue(app.buttons["已锁定聊天"].isHittable)
        shot("noProjects")
        app.buttons["你创建的"].tap()
        XCTAssertEqual(empty.frame, position)
        XCTAssertEqual(hint.frame, caption)
        shot("noCreated")
        app.buttons["与你共享"].tap()
        let shared = app.staticTexts["暂无共享聊天"]
        XCTAssertEqual(shared.frame.midY, position.midY, accuracy: 2)
        XCTAssertEqual(app.staticTexts["与你共享的项目将显示在这里。"].frame.midY, caption.midY, accuracy: 2)
        shot("noShared")
        app.buttons["全部"].firstMatch.tap()
        shot("list")
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.23, dy: 0.63))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 88, dy: -52)),
                    withVelocity: .slow, thenHoldForDuration: 0.35)
        XCTAssertTrue(empty.isHittable)
        XCTAssertEqual(empty.frame.midY, position.midY, accuracy: 1)
        XCTAssertTrue(empty.wait(for: \.frame, toEqual: position, timeout: 2))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 228, dy: -134)),
                    withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(app.buttons["tool-项目"].waitForExistence(timeout: 4))
        shot("returned")
        app.buttons["tool-资料空间"].tap()
        app.buttons["收藏"].tap()
        let assets = app.staticTexts["暂无匹配的资料"]
        XCTAssertTrue(assets.waitForExistence(timeout: 4))
        shot("noAssets")
        XCTAssertEqual(assets.frame.midY, app.frame.midY, accuracy: 3)
        XCTAssertEqual(assets.frame.midX, app.frame.midX, accuracy: 2)
    }

    func testHubScrollAxis() {
        launch("projectUI")
        app.buttons["tab2"].tap()
        app.buttons["tool-资料空间"].tap()
        app.buttons["全部"].firstMatch.tap()
        let folders = app.buttons["文件夹"]
        XCTAssertTrue(folders.waitForExistence(timeout: 3))
        let top = folders.frame.minY
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.65))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 90, dy: -52)),
                    withVelocity: .slow, thenHoldForDuration: 0.35)
        XCTAssertEqual(folders.frame.minY, top, accuracy: 1)
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 32, dy: -185)),
                    withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertLessThan(folders.frame.minY, top - 10)
        let scrolled = folders.frame.minY
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 90, dy: 48)),
                    withVelocity: .slow, thenHoldForDuration: 0.35)
        XCTAssertEqual(folders.frame.minY, scrolled, accuracy: 1)
    }

    func testNestedHubReturn() {
        launch("projectUI")
        app.buttons["tab2"].tap()
        app.buttons["tool-资料空间"].tap()
        app.buttons["全部"].firstMatch.tap()
        let folders = app.buttons["文件夹"]
        XCTAssertTrue(folders.waitForExistence(timeout: 3))
        folders.tap()
        XCTAssertTrue(app.buttons["folder-fixture-0"].waitForExistence(timeout: 3))
        shot("folders")
        app.buttons["folder-fixture-0"].tap()
        XCTAssertTrue(app.buttons["添加"].waitForExistence(timeout: 3))
        drawerDrag(0.36, 0.92, at: 0.47)
        XCTAssertTrue(app.buttons["folder-fixture-0"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["folder-fixture-0"].isHittable)
        drawerDrag(0.37, 0.93, at: 0.53)
        XCTAssertTrue(folders.waitForExistence(timeout: 3))
        XCTAssertTrue(folders.isHittable)
        app.buttons["返回"].firstMatch.tap()
        disappears(app.buttons["hubTab2"])
        XCTAssertTrue(app.buttons["tool-资料空间"].isHittable)
    }

    func testHubDocumentReturn() {
        launch("projectUI")
        app.buttons["tab2"].tap()
        app.buttons["tool-项目"].tap()
        app.buttons["已锁定聊天"].tap()
        XCTAssertTrue(app.staticTexts["暂无已锁定聊天"].waitForExistence(timeout: 3))
        drawerDrag(0.34, 0.94, at: 0.53)
        XCTAssertTrue(app.buttons["openProject-fixture-0"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["暂无已锁定聊天"].exists)
    }

    func testSettingsSwipeInsidePage() {
        openPersonalSettings()
        app.buttons["pref-记忆"].tap()
        XCTAssertTrue(app.buttons["pref-保存的记忆"].waitForExistence(timeout: 3))
        drawerDrag(0.34, 0.94, at: 0.53)
        XCTAssertTrue(app.buttons["pref-记忆"].waitForExistence(timeout: 3))
    }

    func testProjectSheet() {
        launch("projectUI")
        app.buttons["tab2"].tap()
        app.buttons["tool-项目"].tap()
        XCTAssertTrue(app.buttons["openProject-fixture-3"].waitForExistence(timeout:5))
        app.buttons["openProject-fixture-3"].tap()
        XCTAssertTrue(app.buttons["项目选项"].waitForExistence(timeout:4))
        XCTAssertTrue(app.staticTexts["暂无聊天"].waitForExistence(timeout:4))
        shot("blank")
        app.buttons["项目选项"].tap()
        shot("blankOptions")
        app.buttons["编辑指令"].tap()
        let prompt = app.textViews["项目指令"]
        XCTAssertTrue(prompt.waitForExistence(timeout:4))
        let title = app.staticTexts["指令"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout:3))
        shot("start")
        func drag(_ start:Double, _ end:Double) {
            app.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:start)).press(forDuration:0.08,
                thenDragTo:app.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:end)),withVelocity:.slow,thenHoldForDuration:0.3)
        }
        XCTAssertTrue(keyboard.waitForExistence(timeout: 3))
        drag((title.frame.midY - 30) / app.frame.height, 0.55)
        disappears(keyboard)
        shot("halfAfterEdit")
        drag(0.64,0.80)
        shot("scroll")
        let halfY = title.frame.midY / app.frame.height
        XCTAssertGreaterThan(halfY, 0.50)
        drag(halfY - 0.035,0.11)
        shot("expanded")
        let fullY = title.frame.midY / app.frame.height
        XCTAssertLessThan(fullY,0.25)
        drag(fullY - 0.036,halfY - 0.035)
        shot("half")
        XCTAssertEqual(title.frame.midY/app.frame.height,halfY,accuracy:0.04)
        XCTAssertFalse(app.buttons["保存"].firstMatch.isEnabled)
    }

    func testProjectLongPress() {
        launch("projectUI")
        app.buttons["tab2"].tap()
        app.buttons["tool-项目"].tap()
        let project = app.buttons["openProject-fixture-2"]
        let other = app.buttons["openProject-fixture-0"]
        XCTAssertTrue(project.waitForExistence(timeout: 5))
        func longPress() {
            project.coordinate(withNormalizedOffset: CGVector(dx: 0.24, dy: 0.5)).press(forDuration: 0.85)
            XCTAssertTrue(app.buttons["删除"].waitForExistence(timeout: 3))
        }
        longPress()
        for item in ["新建项目聊天", "置顶", "分享", "项目设置"] {
            XCTAssertTrue(app.buttons[item].exists, item)
        }
        shot("press")
        app.buttons["删除"].tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.buttons["取消"].waitForExistence(timeout: 4))
        XCTAssertTrue(alert.staticTexts.containing(NSPredicate(format:"label CONTAINS %@", "读书会")).firstMatch.exists)
        shot("confirm")
        alert.buttons["取消"].tap()
        XCTAssertTrue(project.exists)
        longPress()
        app.buttons["置顶"].tap()
        longPress()
        XCTAssertTrue(app.buttons["取消置顶"].exists)
        app.buttons["项目设置"].tap()
        XCTAssertTrue(app.textFields["projectName"].waitForExistence(timeout: 4))
        XCTAssertEqual(app.textFields["projectName"].value as? String, "读书会")
        app.buttons["关闭"].firstMatch.tap()
        longPress()
        app.buttons["分享"].tap()
        XCTAssertTrue(app.buttons["分享项目名称"].waitForExistence(timeout: 4))
        app.buttons["关闭"].firstMatch.tap()
        longPress()
        app.buttons["删除"].tap()
        XCTAssertTrue(alert.buttons["删除项目"].waitForExistence(timeout: 4))
        alert.buttons["删除项目"].tap()
        disappears(project)
        XCTAssertTrue(other.exists)
        shot("remaining")
        other.press(forDuration: 0.85)
        app.buttons["新建项目聊天"].tap()
        XCTAssertTrue(app.buttons["currentProject"].waitForExistence(timeout: 4))
        XCTAssertEqual(app.buttons["currentProject"].label, "创意写作")
        XCTAssertTrue(keyboard.waitForExistence(timeout: 4))
        drawerDrag(0.34, 0.92, at: 0.38)
        let row = projectRows.firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        row.tap()
        app.buttons["more"].tap()
        app.buttons["新建聊天"].tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 4))
        XCTAssertEqual(app.buttons["currentProject"].label, "创意写作")
        drawerDrag(0.32, 0.95, at: 0.31)
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        XCTAssertEqual(projectRows.count, 1)
    }

    func testProjectRecording() {
        launch("projectUI")
        app.buttons["tab2"].tap()
        app.buttons["tool-项目"].tap()
        XCTAssertTrue(app.buttons["openProject-fixture-0"].waitForExistence(timeout:5))
        shot("projects")
        app.buttons["与你共享"].tap()
        shot("shared")
        app.buttons["全部"].firstMatch.tap()
        app.buttons["openProject-fixture-0"].tap()
        shot("chat")
        app.buttons["数据源"].tap()
        XCTAssertTrue(app.buttons["添加"].exists)
        shot("source")
        app.buttons["项目选项"].tap()
        shot("options")
        app.buttons["编辑项目"].tap()
        XCTAssertTrue(app.buttons["选择图标"].waitForExistence(timeout:4))
        shot("edit")
        app.buttons["选择图标"].tap()
        XCTAssertTrue(app.buttons["完成"].waitForExistence(timeout:4))
        shot("icons")
        app.buttons["天平"].tap()
        app.buttons["黄色"].tap()
        app.buttons["完成"].tap()
        XCTAssertTrue(app.buttons["保存"].firstMatch.isEnabled)
        app.buttons["关闭"].firstMatch.tap()
        app.buttons["项目选项"].tap()
        app.buttons["分享"].tap()
        XCTAssertTrue(app.buttons["分享项目名称"].waitForExistence(timeout:4))
        shot("sharing")
        app.buttons["关闭"].firstMatch.tap()
        app.buttons["项目选项"].tap()
        app.buttons["删除项目"].tap()
        XCTAssertTrue(app.alerts.buttons["取消"].waitForExistence(timeout:4))
        shot("confirm")
        app.alerts.buttons["取消"].tap()
        app.buttons["hubTab2"].tap()
        app.buttons["tool-资料空间"].tap()
        XCTAssertTrue(app.buttons["推荐"].waitForExistence(timeout:4))
        shot("library")
        app.buttons["图像"].firstMatch.tap()
        shot("images")
        app.buttons["全部"].firstMatch.tap()
        shot("files")
        app.buttons["hubTab0"].tap()
        XCTAssertTrue(app.buttons["drawer"].waitForExistence(timeout:4))
    }

    private var projectRows: XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "projectThread-"))
    }

    private func openWritingProject() {
        launch("projectUI")
        app.buttons["tab2"].tap()
        app.buttons["tool-项目"].tap()
        app.buttons["openProject-fixture-3"].tap()
        XCTAssertTrue(app.staticTexts["暂无聊天"].waitForExistence(timeout: 4))
    }

    func testProjectChatReturn() {
        openWritingProject()
        let back = app.buttons["projectBack"]
        shot("before")
        app.buttons["newProjectPrompt"].tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 4))
        XCTAssertTrue(back.isHittable)
        XCTAssertFalse(app.buttons["drawer"].exists)
        XCTAssertFalse(app.staticTexts["greeting"].exists)
        shot("compose")
        XCTAssertFalse(app.buttons["临时聊天"].isHittable)
        XCTAssertEqual(app.buttons["currentProject"].label, "写作")
        editor.typeText("test")
        app.buttons["send"].tap()
        XCTAssertTrue(app.buttons["stop"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["tab2"].waitForExistence(timeout: 3) && app.buttons["tab2"].isSelected)
        shot("thinking")
        drawerDrag(0.35, 0.53, at: 0.44, hold: 0.3)
        XCTAssertTrue(back.isHittable)
        drawerDrag(0.30, 0.91, at: 0.55)
        let row = projectRows.firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        XCTAssertTrue(row.label.contains("test"))
        XCTAssertEqual(projectRows.count, 1)
        XCTAssertTrue(app.buttons["项目选项"].isHittable)
        shot("returned")
        row.tap()
        XCTAssertTrue(back.waitForExistence(timeout: 4))
        XCTAssertFalse(keyboard.exists)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "带上星图")).firstMatch
            .waitForExistence(timeout: 6))
        let complete = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["stop"])
        XCTAssertEqual(XCTWaiter.wait(for: [complete], timeout: 15), .completed)
        shot("reply")
        drawerDrag(0.41, 0.94, at: 0.61)
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        drawerDrag(0.39, 0.92, at: 0.42)
        XCTAssertTrue(app.buttons["openProject-fixture-3"].waitForExistence(timeout: 4))
        shot("projectsAgain")
        drawerDrag(0.35, 0.93, at: 0.54)
        XCTAssertTrue(app.buttons["tool-项目"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["tool-项目"].isHittable)
    }

    func testBlankProjectChatAndDraft() {
        openWritingProject()
        let prompt = app.buttons["newProjectPrompt"]
        prompt.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 4))
        drawerDrag(0.71, 0.96, at: 0.28)
        XCTAssertTrue(app.staticTexts["暂无聊天"].waitForExistence(timeout: 4))
        XCTAssertFalse(keyboard.exists)
        XCTAssertEqual(projectRows.count, 0)
        prompt.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 4))
        editor.typeText("Unsent")
        app.buttons["projectBack"].tap()
        let row = projectRows.firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 4))
        XCTAssertTrue(row.label.contains("Unsent"))
        row.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 4))
        XCTAssertEqual(editor.value as? String, "Unsent")
        app.buttons["currentProject"].tap()
        XCTAssertTrue(prompt.waitForExistence(timeout: 4))
        app.buttons["hubTab2"].tap()
        XCTAssertTrue(app.buttons["tool-项目"].isHittable)
    }

    func testProjectInstructionsAndChat() {
        launch("projects")
        app.buttons["tab2"].tap()
        app.buttons["tool-项目"].tap()
        XCTAssertTrue(app.buttons["createProject"].waitForExistence(timeout:4))
        app.buttons["createProject"].tap()
        let name = app.textFields["projectName"]
        let visible = name.waitForExistence(timeout: 4)
        shot("projectName")
        XCTAssertTrue(visible)
        name.tap()
        name.typeText("Reading")
        app.buttons["保存"].firstMatch.tap()
        let menu = app.buttons["项目选项"]
        XCTAssertTrue(menu.waitForExistence(timeout: 4))
        XCTAssertTrue(app.staticTexts["暂无聊天"].waitForExistence(timeout:4))
        shot("empty")
        menu.tap()
        app.buttons["编辑指令"].tap()
        let prompt = app.textViews["项目指令"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 4))
        XCTAssertTrue(keyboard.waitForExistence(timeout: 3))
        shot("instructions")
        prompt.typeText("Use dates.")
        app.buttons["保存"].firstMatch.tap()
        app.buttons["数据源"].tap()
        XCTAssertTrue(app.buttons["添加"].waitForExistence(timeout: 4))
        app.buttons["项目附件"].tap()
        app.buttons["新建项目聊天"].tap()
        let title = app.buttons["currentProject"]
        XCTAssertTrue(title.waitForExistence(timeout: 4))
        XCTAssertEqual(title.label,"Reading")
        title.tap()
        menu.tap()
        app.buttons["编辑指令"].tap()
        XCTAssertTrue(prompt.waitForExistence(timeout: 3))
        XCTAssertEqual(prompt.value as? String,"Use dates.")
    }

    func testKernelAndTools() {
        launch()
        app.buttons["tab1"].tap()
        XCTAssertTrue(app.buttons["kernelProfile"].waitForExistence(timeout: 3))
        shot("kernel")
        app.scrollViews["kernelChat"].swipeDown()
        app.buttons["extraAction"].tap()
        XCTAssertTrue(app.buttons["相机"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["插件"].exists)
        shot("kernelFiles")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.32)).tap()
        app.buttons["tab2"].tap()
        let codex = app.buttons["tool-Codex"]
        XCTAssertTrue(codex.waitForExistence(timeout: 3))
        shot("tools")
        codex.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["重新排序"].waitForExistence(timeout: 3))
        shot("toolMenu")
        app.buttons["置顶到标签栏"].tap()
        XCTAssertTrue(app.buttons["tab3"].waitForExistence(timeout: 3))
        app.scrollViews["toolsGrid"].swipeUp()
        shot("toolsEnd")
        app.buttons["toolsSettings"].tap()
        let list = app.scrollViews["settingsScroll"]
        XCTAssertTrue(list.waitForExistence(timeout: 3))
        shot("settings")
        list.swipeUp()
        shot("settingsEnd")
        app.buttons["关闭"].firstMatch.tap()
        app.buttons["tab0"].tap()
        XCTAssertTrue(app.buttons["attach"].waitForExistence(timeout: 3))
    }

    func testKernelReplyAndSearch() {
        launch(dark: true)
        app.buttons["drawer"].tap()
        app.buttons["navigate1"].tap()
        let input = app.descendants(matching: .any)["kernelInput"].firstMatch
        XCTAssertTrue(input.waitForExistence(timeout: 4))
        input.tap()
        input.typeText("Hello")
        shot("kernelEditing")
        app.buttons["extraSubmit"].tap()
        XCTAssertTrue(app.staticTexts["Hello"].waitForExistence(timeout: 4))
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "收到啦")).firstMatch.waitForExistence(
                timeout: 5))
        shot("kernelReply")
        app.buttons["extraDrawer"].tap()
        app.buttons["navigate2"].tap()
        let search = app.descendants(matching: .any)["toolSearch"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 4))
        search.tap()
        search.typeText("cod")
        XCTAssertFalse(app.buttons["tool-项目"].exists)
        XCTAssertTrue(app.buttons["tool-Codex"].exists)
        shot("toolSearch")
        app.buttons["extraSubmit"].tap()
        XCTAssertTrue(app.buttons["tool-项目"].waitForExistence(timeout: 3))
    }

    private func openGeneral() {
        launch()
        app.buttons["tab2"].tap()
        app.buttons["toolsSettings"].tap()
        app.buttons["settings-常规"].tap()
        XCTAssertTrue(app.buttons["chatAccent"].waitForExistence(timeout: 3))
    }

    func testGeneralSettings() {
        openGeneral()
        let page = app.scrollViews["page-常规"]
        XCTAssertTrue(page.exists)
        shot("generalTop")
        let start = app.buttons["起始页面"]
        let leftTitle = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: 58, dy: start.frame.midY))
        leftTitle.tap()
        XCTAssertTrue(app.buttons["Codex"].waitForExistence(timeout: 2))
        shot("startMenu")
        app.buttons["聊天"].tap()
        XCTAssertEqual(start.value as? String, "聊天")
        app.buttons["外观"].tap()
        XCTAssertTrue(app.buttons["浅色"].waitForExistence(timeout: 2))
        shot("appearanceMenu")
        app.buttons["跟随系统"].tap()
        app.buttons["referencePhotos"].tap()
        XCTAssertTrue(app.buttons["reference-face"].waitForExistence(timeout: 3))
        shot("photos")
        for id in ["face", "body"] {
            app.buttons["reference-" + id].tap()
            let alert = app.alerts.firstMatch
            XCTAssertTrue(alert.buttons["选择照片"].waitForExistence(timeout: 3))
            XCTAssertTrue(alert.buttons["拍照"].exists)
            shot("photo-" + id)
            alert.buttons["取消"].tap()
        }
        drawerDrag(0.30, 0.91, at: 0.59)
        XCTAssertTrue(start.waitForExistence(timeout: 3))
        XCTAssertEqual(start.value as? String, "聊天")
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.42, dy: 0.80))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -290)),
                   withVelocity: .slow, thenHoldForDuration: 0.25)
        shot("generalMiddle")
        app.buttons["可视化回答"].tap()
        XCTAssertTrue(app.buttons["简洁"].waitForExistence(timeout: 3))
        shot("visualMenu")
        app.buttons["简洁"].tap()
        XCTAssertEqual(app.buttons["可视化回答"].value as? String, "简洁")
        page.swipeUp()
        shot("generalEnd")
        let reasoning = app.buttons["推理选项"]
        reasoning.tap()
        XCTAssertTrue(app.buttons["使用默认设置"].waitForExistence(timeout: 2))
        shot("levels")
        app.buttons["Ultra"].tap()
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.19)).tap()
        XCTAssertEqual(reasoning.value as? String, "已选择 5 项")
        drawerDrag(0.24, 0.92, at: 0.62)
        XCTAssertTrue(app.buttons["settings-常规"].waitForExistence(timeout: 3))
        app.buttons["settings-常规"].tap()
        XCTAssertTrue(start.waitForExistence(timeout: 3))
        XCTAssertEqual(start.value as? String, "聊天")
        shot("generalAgain")
    }

    func testGeneralNickname() {
        openGeneral()
        let field = app.textFields["generalNickname"]
        field.tap()
        field.typeText("ABC\n")
        app.buttons["settingsBack"].tap()
        XCTAssertTrue(app.buttons["settings-账户"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["settings-账户"].label.contains("ABC"))
    }

    func testModelSheetOnEmptyChat() throws {
        launch()
        focus()
        // XCUI's keyboard frame excludes the suggestion bar. Use the app's layout guide.
        let keyboardY = try keyboardTop()
        app.buttons["model"].tap()
        let label = app.buttons["models"]
        XCTAssertTrue(label.waitForExistence(timeout: 3))
        XCTAssertTrue(keyboard.exists)
        XCTAssertEqual(try keyboardTop(), keyboardY, accuracy: 1)
        let track = app.descendants(matching: .any)["effortTrack"]
        XCTAssertEqual(track.frame.maxY, keyboardY, accuracy: 1)
        XCTAssertLessThan(label.frame.maxY, track.frame.minY)
        shot("emptyEffort")
        label.tap()
        let done = app.buttons["modelDone"]
        let last = app.buttons["GPT-4o"]
        XCTAssertTrue(done.waitForExistence(timeout: 4))
        disappears(keyboard)
        shot("emptyModels")
        XCTAssertTrue(last.isHittable)
        XCTAssertLessThan(last.frame.maxY, done.frame.minY)
        XCTAssertTrue(app.buttons["默认"].isSelected)
        let header = app.staticTexts["选择模型"]
        XCTAssertGreaterThan(header.frame.midY, app.frame.height * 0.3)
        let start = app.scrollViews["modelList"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.58))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -270)),
                    withVelocity: .slow, thenHoldForDuration: 0.15)
        shot("largeModels")
        XCTAssertLessThan(header.frame.midY, app.frame.height * 0.22)
        last.tap()
        XCTAssertTrue(last.isSelected)
        done.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["model"].label.contains("GPT-4o"))
        XCTAssertFalse(app.buttons["fast"].exists)
        app.buttons["model"].tap()
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        disappears(keyboard)
        XCTAssertTrue(last.isSelected)
        shot("directModels")
        app.buttons["默认"].tap()
        let top = header.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        top.press(forDuration: 0.05, thenDragTo: top.withOffset(CGVector(dx: 0, dy: 375)))
        disappears(done)
        XCTAssertTrue(keyboard.waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["model"].label.contains("GPT-4o"))
    }

    func testFastModeAndEffortLabels() throws {
        launch()
        focus()
        let top = try keyboardTop()
        let model = app.buttons["model"]
        let title = app.buttons["models"]
        let bolt = app.buttons["fast"]
        let track = app.descendants(matching: .any)["effortTrack"]
        model.tap()
        XCTAssertTrue(bolt.waitForExistence(timeout: 3))
        XCTAssertTrue(title.label.contains("中"))
        XCTAssertLessThanOrEqual(bolt.frame.maxX, title.frame.minX + 1)
        shot("fiveLevels")
        for (i, name) in ["轻度", "中", "高", "极高", "最高"].enumerated() {
            track.coordinate(withNormalizedOffset: CGVector(dx: 0.10 + 0.20 * CGFloat(i), dy: 0.5)).tap()
            XCTAssertTrue(title.label.contains(name))
            XCTAssertEqual(track.value as? String, name)
        }
        bolt.tap()
        XCTAssertTrue(bolt.isSelected)
        XCTAssertTrue(title.label.contains("快速"))
        XCTAssertEqual(try keyboardTop(), top, accuracy: 1)
        shot("fastOn")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.32)).tap()
        disappears(title)
        XCTAssertTrue(model.label.contains("快速"))
        shot("fastComposer")
        model.tap()
        bolt.tap()
        XCTAssertTrue(title.label.contains("最高"))
        XCTAssertFalse(bolt.isSelected)
        bolt.tap()
        track.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)).tap()
        XCTAssertFalse(bolt.isSelected)
        XCTAssertTrue(title.label.contains("中"))
        XCTAssertEqual(try keyboardTop(), top, accuracy: 1)
    }

    func testModelSwitching() {
        launch("夜空笔记")
        focus()
        editor.typeText("draft")
        app.buttons["model"].tap()
        XCTAssertTrue(keyboard.exists)
        app.buttons["models"].tap()
        XCTAssertTrue(app.buttons["GPT-5.1"].waitForExistence(timeout: 4))
        disappears(keyboard)
        app.buttons["GPT-5.1"].tap()
        shot("checked")
        app.buttons["modelDone"].tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 4))
        XCTAssertEqual(editor.value as? String, "draft")
        XCTAssertTrue(app.buttons["model"].label.contains("GPT-5.1"))
        app.buttons["model"].tap()
        let selector = app.buttons["models"]
        XCTAssertTrue(selector.label.contains("中"))
        shot("fiveOne")
        let track = app.descendants(matching: .any)["effortTrack"]
        track.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5)).tap()
        XCTAssertTrue(selector.label.contains("轻度"))
        app.buttons["fast"].tap()
        XCTAssertTrue(selector.label.contains("快速"))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.35)).tap()
        disappears(selector)
        XCTAssertTrue(keyboard.exists)
        XCTAssertEqual(editor.value as? String, "draft")
        XCTAssertTrue(app.buttons["model"].label.contains("快速"))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.35)).tap()
        disappears(keyboard)
        app.buttons["model"].tap()
        selector.tap()
        app.buttons["modelDone"].tap()
        disappears(app.buttons["modelDone"])
        XCTAssertFalse(keyboard.exists)
        XCTAssertEqual(editor.value as? String, "draft")
    }

    func testChatAccent() {
        launch("引用示例")
        shot("defaultChat")
        app.buttons["drawer"].tap()
        XCTAssertTrue(app.buttons["newChat"].waitForExistence(timeout: 3))
        shot("defaultDrawer")
        app.buttons["设置"].firstMatch.tap()
        app.buttons["settings-常规"].tap()
        let picker = app.buttons["chatAccent"]
        XCTAssertTrue(picker.waitForExistence(timeout: 3))
        XCTAssertEqual(picker.value as? String, "黑色")
        shot("general")
        picker.tap()
        XCTAssertTrue(app.buttons["紫色"].waitForExistence(timeout: 3))
        shot("accentMenu")
        for name in ["蓝色", "青色", "绿色", "青柠绿", "黄色", "橙色", "粉色", "洋红色", "紫色", "黑色"] {
            XCTAssertTrue(app.buttons[name].exists, name)
        }
        app.buttons["紫色"].tap()
        XCTAssertEqual(picker.value as? String, "紫色")
        shot("selected")
        app.buttons["settingsBack"].tap()
        app.buttons["关闭"].firstMatch.tap()
        XCTAssertTrue(app.buttons["newChat"].waitForExistence(timeout: 3))
        shot("selectedDrawer")
        app.buttons["thread-引用示例"].tap()
        disappears(app.buttons["newChat"])
        shot("selectedChat")
        focus()
        editor.typeText("test")
        XCTAssertTrue(app.buttons["send"].isHittable)
        shot("selectedSend")
        app.buttons["model"].tap()
        XCTAssertTrue(app.buttons["models"].waitForExistence(timeout: 3))
        shot("purpleEffort")
    }

    func testBlackChatAccentDark() {
        launch("引用示例", dark: true)
        shot("darkChat")
        app.buttons["drawer"].tap()
        XCTAssertTrue(app.buttons["newChat"].waitForExistence(timeout: 3))
        shot("darkDrawer")
        app.buttons["thread-引用示例"].tap()
        disappears(app.buttons["newChat"])
        focus()
        editor.typeText("test")
        shot("darkSend")
        app.buttons["model"].tap()
        XCTAssertTrue(app.buttons["models"].waitForExistence(timeout: 3))
        shot("darkEffort")
    }

    func testAccentSurvivesAppearanceChange() {
        launch("引用示例")
        app.buttons["tab2"].tap()
        app.buttons["toolsSettings"].tap()
        app.buttons["settings-常规"].tap()
        let accent = app.buttons["chatAccent"]
        XCTAssertTrue(accent.waitForExistence(timeout: 3))
        accent.tap()
        app.buttons["黄色"].tap()
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "外观")).firstMatch.tap()
        app.buttons["深色"].tap()
        XCTAssertEqual(accent.value as? String, "黄色")
        shot("darkGeneral")
        accent.tap()
        XCTAssertTrue(app.buttons["黑色"].waitForExistence(timeout: 2))
        shot("darkPicker")
        app.buttons["黑色"].tap()
        XCTAssertEqual(accent.value as? String, "黑色")
        app.buttons["settingsBack"].tap()
        app.buttons["关闭"].firstMatch.tap()
        app.buttons["tab0"].tap()
        focus()
        editor.typeText("test")
        shot("restored")
    }

    func testInlineCardReordering() {
        launch()
        app.buttons["tab2"].tap()
        let source = app.buttons["tool-财务"]
        let target = app.buttons["tool-项目"]
        let frame = target.frame
        let from = source.frame
        source.press(forDuration: 1.0)
        app.buttons["重新排序"].tap()
        let done = app.buttons["完成"]
        XCTAssertTrue(done.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["toolsSettings"].exists)
        shot("reorder")
        let grid = app.scrollViews["toolsGrid"]
        let origin = grid.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let start = origin.withOffset(CGVector(dx: from.midX - grid.frame.minX, dy: from.midY - grid.frame.minY))
        let end = origin.withOffset(CGVector(dx: frame.midX - grid.frame.minX, dy: frame.midY - grid.frame.minY))
        start.press(forDuration: 0.55, thenDragTo: end)
        shot("moved")
        done.tap()
        XCTAssertTrue(app.buttons["toolsSettings"].waitForExistence(timeout: 3))
        XCTAssertEqual(source.frame.midY, frame.midY, accuracy: 2)
        XCTAssertEqual(source.frame.midX, frame.midX, accuracy: 2)
        XCTAssertGreaterThan(target.frame.midY, source.frame.midY)
    }

    func testWorkspaceCustomization() {
        launch()
        app.buttons["tab1"].tap()
        app.buttons["kernelProfile"].tap()
        let name = app.textFields["assistantName"]
        let visible = name.waitForExistence(timeout: 4)
        shot("projectName")
        XCTAssertTrue(visible)
        name.tap()
        name.typeText("2")
        app.buttons["保存"].tap()
        XCTAssertTrue(app.buttons["kernelProfile"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["tab1"].label.contains("2"))
        app.buttons["tab2"].tap()
        app.buttons["tool-Codex"].press(forDuration: 1.1)
        app.buttons["重新排序"].tap()
        XCTAssertTrue(app.buttons["完成"].waitForExistence(timeout: 3))
        shot("reorder")
        app.buttons["完成"].tap()
        app.buttons["tool-项目"].tap()
        let project = app.textFields["项目名称"]
        XCTAssertTrue(project.waitForExistence(timeout: 3))
        project.tap()
        project.typeText("Orion")
        app.buttons["创建"].tap()
        XCTAssertTrue(app.staticTexts["Orion"].waitForExistence(timeout: 3))
    }
    private func openPersonalSettings() {
        launch()
        app.buttons["tab2"].tap()
        app.buttons["toolsSettings"].tap()
        app.buttons["settings-自定义 ChatGPT"].tap()
        XCTAssertTrue(app.buttons["pref-记忆"].waitForExistence(timeout: 3))
    }

    func testPreferenceTour() {
        launch()
        app.buttons["tab2"].tap()
        app.buttons["toolsSettings"].tap()
        app.buttons["settings-账户"].tap()
        XCTAssertTrue(app.buttons["编辑本地资料"].waitForExistence(timeout: 3))
        shot("account")
        app.buttons["settingsBack"].tap()
        app.buttons["settings-自定义 ChatGPT"].tap()
        XCTAssertTrue(app.buttons["pref-记忆"].waitForExistence(timeout: 3))
        shot("custom")
        app.buttons["pref-记忆"].tap()
        XCTAssertTrue(app.buttons["pref-保存的记忆"].waitForExistence(timeout: 3))
        shot("memory")
        app.buttons["pref-保存的记忆"].tap()
        XCTAssertTrue(app.buttons["memoryOptions"].waitForExistence(timeout: 3))
        shot("saved")
        app.scrollViews["page-保存的记忆"].swipeUp()
        app.buttons["memoryOptions"].tap()
        XCTAssertTrue(app.buttons["全部删除"].waitForExistence(timeout: 3))
        shot("memoryMenu")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "筛选")).firstMatch.tap()
        XCTAssertTrue(app.buttons["健康"].waitForExistence(timeout: 3))
        shot("filter")
        app.buttons["健康"].tap()
        app.buttons["settingsBack"].tap()
        app.buttons["settingsBack"].tap()
        app.buttons["pref-行为"].tap()
        XCTAssertTrue(app.buttons["toneMenu"].waitForExistence(timeout: 3))
        shot("behavior")
        app.buttons["toneMenu"].tap()
        XCTAssertTrue(app.buttons["专业可靠"].waitForExistence(timeout: 3))
        shot("tones")
        app.buttons["专业可靠"].tap()
        app.segmentedControls.buttons["Kernel"].tap()
        shot("kernelSettings")
        app.buttons["behaviorSave"].tap()
        XCTAssertTrue(app.buttons["pref-行为"].label.contains("专业可靠"))
        app.buttons["pref-插件"].tap()
        XCTAssertTrue(app.buttons["plugin-Gmail"].waitForExistence(timeout: 4))
        shot("plugins")
        app.scrollViews["page-插件"].swipeUp()
        shot("morePlugins")
        app.buttons["settingsBack"].tap()
        XCTAssertTrue(app.buttons["pref-记忆"].waitForExistence(timeout: 3))
    }

    func testLocalMemoryAndPluginEdits() {
        openPersonalSettings()
        app.buttons["pref-记忆"].tap()
        app.buttons["pref-保存的记忆"].tap()
        app.buttons["memoryOptions"].tap()
        app.buttons["添加记忆"].tap()
        let note = app.textViews["noteText"]
        XCTAssertTrue(note.waitForExistence(timeout: 4))
        note.tap()
        note.typeText("Orion")
        app.buttons["保存"].tap()
        XCTAssertTrue(app.buttons["Orion"].waitForExistence(timeout: 4))
        let search = app.textFields["settingsSearch"]
        search.tap()
        search.typeText("Ori")
        XCTAssertTrue(app.buttons["Orion"].exists)
        app.buttons["清除"].tap()
        app.buttons["memoryOptions"].tap()
        app.buttons["全部删除"].tap()
        app.alerts.buttons["取消"].tap()
        XCTAssertTrue(app.buttons["Orion"].exists)
        app.buttons["settingsBack"].tap()
        app.buttons["settingsBack"].tap()
        app.buttons["pref-插件"].tap()
        search.tap()
        search.typeText("Marketing")
        app.buttons["plugin-Marketing"].tap()
        app.buttons["添加到本地"].tap()
        app.buttons["settingsBack"].tap()
        XCTAssertTrue(app.buttons["pref-插件"].label.contains("17"))
    }

    func testBehaviorKeyboardAndBack() {
        openPersonalSettings()
        app.buttons["pref-行为"].tap()
        let field = app.textViews["behaviorText"]
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        field.tap()
        field.typeText("Orion")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4))
        shot("behaviorKeyboard")
        app.buttons["behaviorSave"].tap()
        app.buttons["pref-行为"].tap()
        XCTAssertTrue(field.waitForExistence(timeout: 3))
        XCTAssertTrue((field.value as? String)?.contains("Orion") == true)
        app.buttons["settingsBack"].tap()
        app.buttons["pref-记忆"].tap()
        app.switches["memorySwitch"].tap()
        disappears(app.buttons["pref-保存的记忆"])
        app.switches["memorySwitch"].tap()
        XCTAssertTrue(app.buttons["pref-保存的记忆"].waitForExistence(timeout: 3))
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: 0.6))
        start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.6)))
        XCTAssertTrue(app.buttons["pref-行为"].waitForExistence(timeout: 3))
    }

    private func ask(_ view: XCUIElement) {
        XCTAssertTrue(view.waitForExistence(timeout: 4))
        view.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.25)).press(forDuration: 0.85)
        let ask = app.descendants(matching: .any)["询问 ChatNest"].firstMatch
        shot("rainMenu")
        XCTAssertTrue(ask.waitForExistence(timeout: 3))
        ask.tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 4))
        XCTAssertTrue((editor.value as? String)?.contains("”") == true)
        XCTAssertTrue(app.buttons["send"].isHittable)
    }

    private func assertBottomNavigation() {
        for id in ["tab0", "tab1", "tab2"] {
            let tab = app.buttons[id]
            XCTAssertTrue(tab.waitForExistence(timeout: 2) && tab.isHittable, "Missing bottom tab " + id)
            XCTAssertGreaterThan(tab.frame.minY, app.buttons["model"].frame.maxY)
        }
    }

    func testQuoteKeyboardDismissAndRefocus() throws {
        launch("雨天散步", slow: true)
        let answer = app.textViews["replyBody"].firstMatch
        ask(answer)
        let original = try XCTUnwrap(editor.value as? String)
        editor.typeText("draft")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.55, dy: 0.42)).tap()
        disappears(keyboard)
        shot("quoteDismissed")
        assertBottomNavigation()
        XCTAssertEqual(editor.value as? String, original + "draft")
        app.buttons["tab1"].tap()
        XCTAssertTrue(app.scrollViews["kernelChat"].waitForExistence(timeout: 3))
        app.buttons["tab0"].tap()
        XCTAssertTrue(editor.waitForExistence(timeout: 3))
        XCTAssertEqual(editor.value as? String, original + "draft")
        assertBottomNavigation()
        focus()
        XCTAssertFalse(app.buttons["tab1"].exists && app.buttons["tab1"].isHittable)
        XCTAssertTrue(app.buttons["send"].isHittable)
        XCTAssertLessThanOrEqual(app.buttons["model"].frame.maxY, try keyboardTop())
        shot("quoteRefocus")
        app.buttons["send"].tap()
        disappears(keyboard)
        XCTAssertTrue(app.buttons["tab1"].isHittable)
    }

    func testQuoteWithActiveKeyboard() throws {
        launch("雨天散步")
        focus()
        editor.typeText("hello")
        ask(app.textViews["replyBody"].firstMatch)
        XCTAssertTrue((editor.value as? String)?.hasSuffix("hello") == true)
        XCTAssertTrue(app.buttons["send"].isHittable)
        XCTAssertLessThanOrEqual(app.buttons["send"].frame.maxY, try keyboardTop())
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.38))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.96)))
        disappears(keyboard)
        shot("quoteSwiped")
        assertBottomNavigation()
        focus()
        XCTAssertTrue((editor.value as? String)?.hasSuffix("hello") == true)
    }

    func testHistoricalUsageMenu() {
        launch("雨天散步")
        let body = app.textViews["replyBody"].firstMatch
        XCTAssertTrue(body.waitForExistence(timeout: 4))
        body.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.25)).press(forDuration: 0.85)
        let item = app.descendants(matching: .any)["用量明细"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 3))
        XCTAssertTrue(app.descendants(matching: .any)["询问 ChatNest"].firstMatch.exists)
        item.tap()
        XCTAssertTrue(app.staticTexts["这条回复没有用量记录"].waitForExistence(timeout: 4))
        app.buttons["closeReplyUsage"].tap()
        app.buttons["更多操作"].firstMatch.tap()
        app.buttons["用量明细"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["这条回复没有用量记录"].waitForExistence(timeout: 4))
    }

    func testLongPressQuote() throws {
        launch("雨天散步", slow: true)
        ask(app.textViews["replyBody"].firstMatch)
        shot("rainQuote")
        XCTAssertTrue(editor.isHittable, editor.debugDescription)
        XCTAssertLessThanOrEqual(app.buttons["model"].frame.maxY, try keyboardTop())
        XCTAssertLessThanOrEqual(app.buttons["更多操作"].firstMatch.frame.maxY, editor.frame.minY)
        editor.typeText("again")
        app.buttons["send"].tap()
        XCTAssertTrue(app.staticTexts["waiting"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label CONTAINS %@", "” again")).firstMatch.isHittable)
        shot("rainSent")
    }

    func testGeneratedImage() {
        launch("生成图像")
        let image = app.buttons["generatedImage"]
        XCTAssertTrue(image.waitForExistence(timeout: 5))
        image.tap()
        XCTAssertTrue(app.buttons["分享或保存"].waitForExistence(timeout: 5))
        app.buttons["关闭"].tap()
        XCTAssertTrue(image.waitForExistence(timeout: 5))
    }

    func testImagePreview() {
        launch()
        app.buttons["tab2"].tap()
        app.buttons["tool-图像"].tap()
        app.buttons["预览动效"].tap()
        let dots = app.descendants(matching: .any)["imageProgress"].firstMatch
        XCTAssertTrue(dots.waitForExistence(timeout: 6))
        Thread.sleep(forTimeInterval: 2.2)
        shot("dots")
        let card = app.buttons["imageCard"]
        XCTAssertTrue(card.waitForExistence(timeout: 12))
        Thread.sleep(forTimeInterval: 1.5)
        shot("card")
        card.tap()
        XCTAssertTrue(app.buttons["closeImage"].waitForExistence(timeout: 4))
        XCTAssertTrue(app.buttons["分享"].firstMatch.exists)
        XCTAssertTrue(app.buttons["标注"].exists)
        shot("viewer")
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["closeImage"].tap()
        disappears(app.buttons["closeImage"])
        XCTAssertTrue(card.exists)
    }

    func testPromptMenuAndMessageTimes() {
        launch("时间菜单")
        XCTAssertEqual(app.staticTexts.matching(identifier: "timeDivider").count, 1)
        let prompt = app.staticTexts["这不就又有硅又有碳基吗"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 3))
        shot("timeGap")
        prompt.press(forDuration: 0.8)
        let select = app.buttons["选择文本"]
        XCTAssertTrue(select.waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["分享提示"].exists)
        let divider = app.staticTexts["timeDivider"].label
        XCTAssertFalse(divider.isEmpty)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label == %@", divider)).count >= 2)
        shot("promptMenu")
        select.tap()
        XCTAssertTrue(app.navigationBars["选择文本"].waitForExistence(timeout: 3))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons.matching(identifier: "更多操作").element(boundBy: 1).tap()
        XCTAssertTrue(app.buttons["重试"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["已使用 GPT-6.3 Astra"].exists)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "今天 [0-9]{2}:[0-9]{2}")).count >= 2)
        XCTAssertTrue(app.buttons["在新聊天中创建分支对话"].exists)
        XCTAssertTrue(app.buttons["搜索网页"].exists)
        shot("replyTime")
    }

    func testReplyDetailsNearComposer() {
        launch("长回复菜单")
        let menu = app.buttons.matching(identifier: "更多操作").element(boundBy: 1)
        XCTAssertTrue(menu.waitForExistence(timeout: 4))
        menu.tap()
        let branch = app.buttons["在新聊天中创建分支对话"]
        XCTAssertTrue(branch.waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["昨天 23:59"].exists)
        XCTAssertEqual(app.staticTexts["timeDivider"].label, "昨天 23:58")
        let model = app.staticTexts["已使用 GPT-6.3 Astra"]
        XCTAssertLessThan(branch.frame.midY, model.frame.midY)
        XCTAssertLessThan(model.frame.midY, app.buttons["重试"].frame.midY)
        XCTAssertLessThan(app.buttons["重试"].frame.midY, app.buttons["搜索网页"].frame.midY)
        shot("menuAbove")
    }

    func testEarlierReplyDetailsDuringGeneration() {
        launch("时间菜单", slow: true)
        focus()
        editor.typeText("Again")
        app.buttons["send"].tap()
        XCTAssertTrue(app.buttons["stop"].waitForExistence(timeout: 2))
        app.buttons.matching(identifier: "更多操作").element(boundBy: 1).tap()
        XCTAssertTrue(app.staticTexts["已使用 GPT-6.3 Astra"].waitForExistence(timeout: 2))
        shot("earlierReply")
    }

    func testBranchAndBackgroundRetry() {
        launch("雨天散步", slow: true)
        let more = app.buttons["更多操作"].firstMatch
        more.tap()
        let branch = app.buttons["在新聊天中创建分支对话"]
        XCTAssertTrue(branch.waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["时间未记录"].exists)
        XCTAssertTrue(app.staticTexts["模型未记录"].exists)
        shot("branchMenu")
        branch.tap()
        let parent = app.buttons["branchSource"]
        XCTAssertTrue(parent.waitForExistence(timeout: 3))
        shot("branchChat")
        parent.tap()
        disappears(parent)
        more.tap()
        app.buttons["重试"].tap()
        XCTAssertTrue(app.staticTexts["waiting"].waitForExistence(timeout: 2))
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        XCTAssertTrue(more.waitForExistence(timeout: 22))
        XCTAssertTrue(app.textViews["replyBody"].firstMatch.exists)
        shot("retried")
        more.tap()
        XCTAssertTrue(app.buttons["搜索网页"].waitForExistence(timeout: 2))
        shot("liveMenu")
    }

    func testOlderPageQuote() throws {
        launch("分页引用", slow: true)
        for _ in 0..<12 {
            if app.buttons["查看更早消息"].isHittable { break }
            app.swipeDown(velocity: .fast)
        }
        app.buttons["查看更早消息"].tap()
        ask(app.textViews["replyBody"].firstMatch)
        shot("historyQuote")
        XCTAssertTrue(app.textViews.matching(NSPredicate(format: "value == %@", "回答 21")).firstMatch.isHittable)
        XCTAssertTrue(editor.isHittable, editor.debugDescription)
        editor.typeText("followup")
        app.buttons["send"].tap()
        XCTAssertTrue(app.staticTexts["waiting"].waitForExistence(timeout: 2))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format:"label CONTAINS %@", "” followup")).firstMatch.isHittable)
    }

    func testSearchAndQuote() {
        launch(slow: true)
        app.buttons["drawer"].tap()
        app.buttons["搜索聊天"].tap()
        let query = app.textFields["historyQuery"]
        XCTAssertTrue(query.waitForExistence(timeout: 4))
        XCTAssertTrue(keyboard.waitForExistence(timeout: 3))
        shot("recent")
        query.typeText("Swift")
        XCTAssertTrue(app.buttons["category-聊天"].waitForExistence(timeout: 3))
        app.buttons["category-聊天"].tap()
        disappears(keyboard)
        XCTAssertTrue(app.buttons["result-周末观星"].waitForExistence(timeout: 3))
        shot("chatResults")
        app.buttons["清除搜索"].tap()
        XCTAssertTrue(keyboard.waitForExistence(timeout: 3))
        query.typeText("Orion")
        app.buttons["category-页面"].tap()
        XCTAssertTrue(app.buttons["result-观星页面使用指南"].waitForExistence(timeout: 3))
        shot("pageResults")
        app.buttons["result-观星页面使用指南"].tap()
        app.buttons["完成"].firstMatch.tap()
        app.buttons["清除搜索"].tap()
        app.buttons["关闭搜索"].tap()
        XCTAssertTrue(app.buttons["newChat"].waitForExistence(timeout: 3))
        app.buttons["搜索聊天"].tap()
        XCTAssertTrue(query.waitForExistence(timeout: 4))
        app.buttons["result-周末观星"].tap()
        XCTAssertTrue(app.buttons["更多操作"].firstMatch.waitForExistence(timeout: 4))
        let paragraph = app.textViews.matching(NSPredicate(format: "value CONTAINS %@", "如果有云")).firstMatch
        ask(paragraph)
        XCTAssertFalse((editor.value as? String)?.contains("**") == true)
        shot("quoteBar")
        editor.typeText("test")
        app.buttons["send"].tap()
        XCTAssertTrue(app.staticTexts["waiting"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.activityIndicators.firstMatch.exists)
        shot("thinking")
        XCTAssertFalse((editor.value as? String)?.contains("”") == true)
        disappears(app.staticTexts["waiting"])
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "可以从一小片夜空开始")).firstMatch.exists)
        shot("firstReply")
        app.buttons["stop"].tap()
    }
}
