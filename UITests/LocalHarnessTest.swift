#if CHATNEST_LIVE_TEST
    import XCTest

    final class LocalHarnessTest: XCTestCase {
        @MainActor func testLocalModel() throws {
            let app = XCUIApplication()
            app.launchArguments = ["-ui-test", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
            app.launch()
            XCTAssertTrue(app.buttons["tab2"].waitForExistence(timeout: 6))
            app.buttons["tab2"].tap()
            if !app.buttons["toolsSettings"].waitForExistence(timeout: 2) {
                app.buttons["tab2"].tap()
            }
            app.buttons["toolsSettings"].tap()
            app.buttons["settings-模型服务"].tap()
            let connect = app.buttons["connectHost"]
            XCTAssertTrue(connect.waitForExistence(timeout: 4))
            if !connect.isHittable { app.scrollViews["page-模型服务"].swipeUp() }
            connect.tap()
            XCTAssertTrue(app.descendants(matching: .any)["connectedHost"].firstMatch.waitForExistence(timeout: 12))
            app.buttons["settingsBack"].tap()
            app.buttons["关闭"].firstMatch.tap()
            app.buttons["tab0"].tap()
            let field = app.textViews["editor"]
            field.tap()
            field.typeText("Reply with just OK.")
            app.buttons["send"].tap()
            XCTAssertTrue(app.buttons["复制"].firstMatch.waitForExistence(timeout: 120))
            XCTAssertFalse(app.buttons["retry"].exists)
            app.buttons["tab1"].tap()
            let kernel = app.descendants(matching: .any)["kernelInput"].firstMatch
            kernel.tap()
            kernel.typeText("Reply with just YES.")
            app.buttons["extraSubmit"].tap()
            let answer = app.staticTexts.matching(
                NSPredicate(format: "label CONTAINS[c] 'YES' AND NOT label CONTAINS 'Reply'")
            ).firstMatch
            XCTAssertTrue(answer.waitForExistence(timeout: 120))
        }
    }
#endif
