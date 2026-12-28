import XCTest

final class ChatUITests: XCTestCase {
    private var app: XCUIApplication!
    override func setUpWithError() throws {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }
    private func launch(_ fixture: String = "", dark: Bool = false, slow: Bool = false) {
        app = XCUIApplication()
        app.launchArguments = ["-ui-test", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        if slow { app.launchArguments.append("-slow-first-token") }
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
        XCTAssertTrue(app.descendants(matching: .any)["接下来呢？"].waitForExistence(timeout: 3))
        shot("quote")
        focus()
        let top = try keyboardTop()
        app.buttons["model"].tap()
        XCTAssertTrue(app.buttons["models"].waitForExistence(timeout: 3))
        shot("effort")
        if abs(top - 503) > 4 { shot("effortMismatch") }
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
        XCTAssertTrue(app.staticTexts["你好，今天过得怎么样？"].waitForExistence(timeout: 4))
    }

    func testEmptyDismissKeepsToolbar() {
        launch()
        focus()
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.29))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.96)))
        disappears(keyboard)
        XCTAssertTrue(app.buttons["model"].exists)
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
        XCTAssertTrue(app.descendants(matching: .any)["接下来呢？"].waitForExistence(timeout: 4))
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

    func testWorkspaceCustomization() {
        launch()
        app.buttons["tab1"].tap()
        app.buttons["kernelProfile"].tap()
        let name = app.textFields["assistantName"]
        XCTAssertTrue(name.waitForExistence(timeout: 4))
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
        app.buttons["更多操作"].firstMatch.tap()
        app.buttons["引用"].tap()
        let quote = app.buttons["cancelQuote"]
        XCTAssertTrue(quote.waitForExistence(timeout: 4))
        XCTAssertTrue(quote.label.hasPrefix("可以从一小片夜空开始。"))
        XCTAssertFalse(quote.label.contains("**"))
        shot("quoteBar")
        editor.typeText("test")
        app.buttons["send"].tap()
        XCTAssertTrue(app.staticTexts["waiting"].waitForExistence(timeout: 2))
        XCTAssertFalse(app.activityIndicators.firstMatch.exists)
        shot("thinking")
        XCTAssertFalse(quote.exists)
        disappears(app.staticTexts["waiting"])
        XCTAssertTrue(
            app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "可以从一小片夜空开始")).firstMatch.exists)
        shot("firstReply")
        app.buttons["stop"].tap()
    }
}
