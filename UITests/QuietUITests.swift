import XCTest

final class QuietUITests: XCTestCase {
    func testRoundTrip() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-ui-test", "-ui-test-clean",
        ]
        app.launch()
        func tap(_ item: XCUIElement) {
            XCTAssertTrue(item.present(timeout: 6), item.description)
            item.tap()
        }
        func snap(_ title: String) {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.lifetime = .keepAlways
            image.name = title
            add(image)
        }
        XCTAssertTrue(app.staticTexts["规则已就绪"].present(timeout: 10))
        snap("home")
        tap(app.buttons["newSMS"].firstMatch)
        let title = app.textFields["ruleTitle"]
        tap(title)
        title.typeText("DemoRule")
        let field = app.descendants(matching: .any)["condition"].firstMatch
        tap(field)
        field.typeText("testoffer")
        snap("editor")
        tap(app.buttons["previewRule"])
        tap(app.buttons["saveRule"])
        XCTAssertTrue(app.staticTexts["规则已就绪"].present(timeout: 5))
        app.terminate()
        app.launchArguments.removeLast()
        app.launch()
        tap(app.buttons["试一条短信"].firstMatch)
        let input = app.descendants(matching: .any)["testBody"].firstMatch
        tap(input)
        input.typeText("testoffer")
        tap(app.buttons["testNow"])
        XCTAssertTrue(app.staticTexts["verdict"].present(timeout: 5))
        XCTAssertTrue(app.staticTexts["verdict"].label.contains("DemoRule"))
        snap("test")
        tap(app.navigationBars.buttons.element(boundBy: 0))
        tap(app.buttons["smsSettings"].firstMatch)
        let info = app.descendants(matching: .any)["loadedModel"].firstMatch
        if !info.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(info.present(timeout: 6))
        snap("settings")
    }
}

extension QuietUITests {
    func testUseTemplateTwice() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-ui-test", "-ui-test-clean",
        ]
        app.launch()
        func tap(_ item: XCUIElement) {
            XCTAssertTrue(item.present(timeout: 5))
            item.tap()
        }
        tap(app.buttons["smsRules"].firstMatch)
        for suffix in ["A", "B"] {
            let candidates = app.buttons.matching(
                NSPredicate(format: "label BEGINSWITH %@ AND NOT label CONTAINS %@", "保留银行通知", "通知A"))
            tap(candidates.firstMatch)
            let title = app.textFields["ruleTitle"]
            tap(title)
            title.typeText(suffix)
            tap(app.buttons["previewRule"])
            tap(app.buttons["saveRule"])
        }
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "twoTemplates"
        shot.lifetime = .keepAlways
        add(shot)
        for name in ["通知A", "通知B"] {
            XCTAssertTrue(
                app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", name))
                    .firstMatch
                    .present(timeout: 3), name)
        }
    }
}

extension QuietUITests {
    func testSampleFlow() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-ui-test", "-ui-test-clean",
        ]
        app.launch()
        func reveal(_ e: XCUIElement, line: UInt = #line) {
            if !e.present(timeout: 1.5) || !e.isHittable {
                app.swipeUp(velocity: .slow)
            }
            XCTAssertTrue(e.present(timeout: 5), e.description, line: line)
        }
        func press(_ e: XCUIElement, line: UInt = #line) {
            reveal(e, line: line)
            e.tap()
        }
        func capture(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        press(app.buttons["试一条短信"].firstMatch)
        press(app.buttons["选取样例"].firstMatch)
        press(app.buttons.matching(NSPredicate(format: "label CONTAINS '领券下单'")).firstMatch)
        let verdict = app.staticTexts["verdict"]
        XCTAssertTrue(verdict.present(timeout: 5))
        XCTAssertTrue(verdict.label.contains("营销与促销"))
        XCTAssertTrue(
            app.descendants(matching: .any)["modelScore"].firstMatch.present(timeout: 3))
        capture("modelComparison")
        press(app.buttons["draftRule"].firstMatch)
        let term = app.descendants(matching: .any).matching(identifier: "condition").element(boundBy: 1)
        reveal(term)
        capture("draft")
        press(app.buttons["previewRule"])
        XCTAssertTrue(app.alerts.firstMatch.present(timeout: 4))
        press(app.alerts.buttons.firstMatch)
        press(app.buttons["取消"].firstMatch)
        press(app.buttons["saveCase"])
        press(app.buttons["确认保存到本机"].firstMatch)
        XCTAssertTrue(app.buttons["saveCase"].present(timeout: 5))
        press(app.descendants(matching: .any)["runReview"].firstMatch)
        XCTAssertTrue(app.staticTexts["符合预期"].present(timeout: 8))
        capture("review")
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS '26 / 26'")).firstMatch
                .present(
                    timeout: 3))
        app.terminate()
        app.launchArguments.removeLast()
        app.launch()
        press(app.buttons["试一条短信"].firstMatch)
        reveal(app.buttons.containing(NSPredicate(format: "label CONTAINS '个人样例（1）'")).firstMatch)
    }
}

extension QuietUITests {
    func testCategoryRouting() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-ui-test", "-ui-test-clean",
        ]
        app.launch()
        func button(_ name: String) -> XCUIElement { app.buttons[name].firstMatch }
        func tap(_ name: String, line: UInt = #line) {
            let element = button(name)
            if !element.present(timeout: 2) || !element.isHittable {
                app.swipeUp(velocity: .slow)
            }
            XCTAssertTrue(element.present(timeout: 5), name, line: line)
            element.tap()
        }
        func capture(_ name: String) {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        app.buttons["smsCategories"].firstMatch.tap()
        XCTAssertTrue(button("systemFolders").present(timeout: 5))
        let summary = button("systemFolders").label.filter { !$0.isWhitespace }
        XCTAssertTrue(summary.contains("交易信息财务、订单、提醒"), summary)
        XCTAssertTrue(summary.contains("推广信息优惠券"), summary)
        XCTAssertFalse(summary.contains("天气") || summary.contains("运营商"))
        capture("categories")
        tap("systemFolders")
        XCTAssertTrue(button("preset-2").present(timeout: 5))
        capture("defaultFolders")
        tap("preset-2")
        capture("folders")
        tap("saveFolders")
        tap("按场景")
        tap("route-pickup")
        tap("choose-orders")
        capture("route")
        tap("previewRoute")
        XCTAssertTrue(app.staticTexts["符合预期"].present(timeout: 6))
        capture("previewRoute")
        tap("saveRule")
        XCTAssertTrue(button("route-pickup").present(timeout: 5))
        app.terminate()
        app.launchArguments.removeLast()
        app.launch()
        app.buttons["smsCategories"].firstMatch.tap()
        tap("按场景")
        XCTAssertTrue(button("route-pickup").present(timeout: 6))
        XCTAssertTrue(button("route-pickup").label.contains("订单"), button("route-pickup").label)
        XCTAssertTrue(button("systemFolders").label.contains("优惠券"), button("systemFolders").label)
        capture("customized")
        tap("smsLab")
        tap("选取样例")
        app.buttons.matching(NSPredicate(format: "label CONTAINS '取件码 1234'")).firstMatch.tap()
        let path = app.descendants(matching: .any)["systemPath"].firstMatch
        XCTAssertTrue(path.present(timeout: 5))
        XCTAssertTrue((path.label + (path.value as? String ?? "")).contains("订单"), path.description)
        capture("routedMessage")
    }
}

extension QuietUITests {
    func testReplaceOneFolder() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-ui-test", "-ui-test-clean",
        ]
        app.launch()
        func tap(_ key: String, line: UInt = #line) {
            let item = app.buttons[key].firstMatch
            if !item.present(timeout: 2) || !item.isHittable { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(item.present(timeout: 5), key, line: line)
            item.tap()
        }
        app.buttons["smsCategories"].firstMatch.tap()
        tap("systemFolders")
        tap("folder-carrier")
        tap("folder-health")
        tap("用健康替换提醒")
        tap("saveFolders")
        let folders = app.buttons["systemFolders"].firstMatch
        XCTAssertTrue(folders.present(timeout: 5))
        XCTAssertTrue(folders.label.contains("健康"), folders.label)
        XCTAssertFalse(folders.label.contains("提醒"), folders.label)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "swapped"
        shot.lifetime = .keepAlways
        add(shot)
        tap("systemFolders")
        tap("preset-1")
        tap("取消")
        XCTAssertTrue(folders.present(timeout: 5))
        XCTAssertTrue(folders.label.contains("优惠券"))
        XCTAssertFalse(folders.label.contains("公共服务"))
    }
}

extension QuietUITests {
    func testCategoryKeywords() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-ui-test", "-ui-test-clean",
        ]
        app.launch()
        func tap(_ element: XCUIElement, line: UInt = #line) {
            XCTAssertTrue(element.present(timeout: 5), element.description, line: line)
            element.tap()
        }
        func snap(_ title: String) {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = title
            image.lifetime = .keepAlways
            add(image)
        }
        tap(app.buttons["smsCategories"].firstMatch)
        tap(app.buttons["destination-finance"].firstMatch)
        let entry = app.textFields["keywordInput"].firstMatch
        tap(entry)
        entry.typeText("parkpay,garagebill")
        tap(app.buttons["addKeywords"].firstMatch)
        XCTAssertTrue(app.staticTexts["garagebill"].firstMatch.present(timeout: 5))
        snap("keywords")
        app.terminate()
        app.launchArguments.removeLast()
        app.launch()
        tap(app.buttons["试一条短信"].firstMatch)
        let test = app.descendants(matching: .any)["testBody"].firstMatch
        tap(test)
        test.typeText("ParkPay")
        tap(app.buttons["testNow"].firstMatch)
        let verdict = app.staticTexts["verdict"].firstMatch
        XCTAssertTrue(verdict.present(timeout: 5))
        XCTAssertTrue(verdict.label.contains("parkpay"), verdict.label)
        let path = app.descendants(matching: .any)["systemPath"].firstMatch
        XCTAssertTrue((path.label + (path.value as? String ?? "")).contains("财务"), path.description)
        tap(app.navigationBars.buttons.element(boundBy: 0))
        tap(app.buttons["smsCategories"].firstMatch)
        let marketing = app.buttons["marketingMode"].firstMatch
        if !marketing.isHittable { app.swipeUp(velocity: .slow) }
        tap(marketing)
        tap(app.buttons["marketing-quiet"].firstMatch)
        snap("marketing")
        tap(app.buttons["previewMarketing"].firstMatch)
        tap(app.buttons["saveRule"].firstMatch)
        XCTAssertTrue(marketing.present(timeout: 5))
        XCTAssertTrue(
            (marketing.label + (marketing.value as? String ?? "")).contains("少打扰"), marketing.description)
    }
}

extension XCUIElement {
    fileprivate func present(timeout: TimeInterval) -> Bool {
        exists || waitForExistence(timeout: timeout)
    }
}

extension QuietUITests {
    func testPhone() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-ui-test", "-ui-test-clean",
        ]
        app.launch()
        func tap(_ element: XCUIElement, line: UInt = #line) {
            XCTAssertTrue(element.present(timeout: 7), element.description, line: line)
            element.tap()
        }
        func snap(_ name: String) {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        tap(app.tabBars.buttons["电话"].firstMatch)
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "1511")).firstMatch.present(
                timeout: 6))
        snap("phone")
        tap(app.buttons["lookupCalls"].firstMatch)
        let search = app.textFields["lookupText"].firstMatch
        tap(search)
        search.typeText("4000895558")
        let row = app.buttons["lookup-4000895558"].firstMatch
        XCTAssertTrue(row.present(timeout: 5))
        XCTAssertTrue(row.label.contains("中信信用卡营销专线"), row.label)
        tap(row)
        XCTAssertTrue(app.buttons["为此号码建电话规则"].firstMatch.present(timeout: 5))
        XCTAssertFalse(app.buttons["为此号码建短信规则"].firstMatch.exists)
        snap("lookup")
        tap(app.navigationBars.buttons.element(boundBy: 0))
        tap(app.navigationBars.buttons.element(boundBy: 0))
        tap(app.buttons["addCall"].firstMatch)
        let number = app.textFields["callNumber"].firstMatch
        tap(number)
        number.typeText("13800000001")
        snap("callEditor")
        tap(app.buttons["saveCall"].firstMatch)
        tap(app.buttons["确认拦截"].firstMatch)
        tap(app.buttons["callRules"].firstMatch)
        XCTAssertTrue(app.buttons["undoCalls"].firstMatch.present(timeout: 6))
        app.terminate()
        app.launchArguments.removeLast()
        app.launch()
        tap(app.tabBars.buttons["电话"].firstMatch)
        tap(app.buttons["callRules"].firstMatch)
        let personal = app.buttons.matching(NSPredicate(format: "label CONTAINS '13800000001'")).firstMatch
        XCTAssertTrue(personal.present(timeout: 6))
        snap("phoneRule")
        tap(app.buttons["undoCalls"].firstMatch)
        XCTAssertTrue(personal.waitForNonExistence(timeout: 4))
        tap(app.navigationBars.buttons.element(boundBy: 0))
        tap(app.buttons["phoneUpdates"].firstMatch)
        XCTAssertTrue(app.buttons["checkPhone"].firstMatch.present(timeout: 6))
        snap("updates")
    }
}

extension QuietUITests {
    func testIndependentSettings() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-ui-test", "-ui-test-clean",
        ]
        app.launch()
        func tap(_ target: XCUIElement, line: UInt = #line) {
            XCTAssertTrue(target.present(timeout: 6), target.description, line: line)
            target.tap()
        }
        func button(_ name: String) -> XCUIElement { app.buttons[name].firstMatch }
        func back() { tap(app.navigationBars.buttons.element(boundBy: 0)) }
        func change(_ id: String) {
            let box = app.switches[id].firstMatch
            XCTAssertTrue(box.present(timeout: 5))
            box.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
        func snap(_ name: String) {
            let image = XCTAttachment(screenshot: app.screenshot())
            image.name = name
            image.lifetime = .keepAlways
            add(image)
        }
        XCTAssertTrue(button("smsSettings").present(timeout: 8))
        XCTAssertFalse(button("callSettings").exists)
        snap("sms")
        tap(button("smsSettings"))
        XCTAssertFalse(app.switches["callEnabled"].exists)
        XCTAssertTrue(app.switches["smsEnabled"].firstMatch.present(timeout: 5))
        snap("smsPreferences")
        change("smsEnabled")
        tap(app.tabBars.buttons["电话"].firstMatch)
        XCTAssertFalse(button("smsRules").exists)
        snap("calls")
        tap(button("callSettings"))
        XCTAssertFalse(app.switches["smsEnabled"].exists)
        XCTAssertEqual(app.switches["callEnabled"].firstMatch.value as? String, "1")
        snap("callPreferences")
        change("callEnabled")
        back()
        XCTAssertTrue(button("resumeCalls").present(timeout: 6))
        tap(app.tabBars.buttons["短信"].firstMatch)
        XCTAssertTrue(app.switches["smsEnabled"].firstMatch.present(timeout: 5))
        back()
        XCTAssertTrue(button("resumeSMS").present(timeout: 5))
        snap("pausedSMS")
        tap(button("resumeSMS"))
        XCTAssertTrue(app.staticTexts["规则已就绪"].firstMatch.present(timeout: 5))
        tap(app.tabBars.buttons["通用"].firstMatch)
        XCTAssertFalse(app.switches["smsEnabled"].exists)
        XCTAssertFalse(app.switches["callEnabled"].exists)
        snap("general")
        tap(button("startPage"))
        tap(button("上次使用"))
        tap(app.tabBars.buttons["电话"].firstMatch)
        XCTAssertTrue(button("resumeCalls").present(timeout: 5))
        app.terminate()
        app.launchArguments.removeLast()
        app.launch()
        XCTAssertTrue(button("resumeCalls").present(timeout: 7))
        tap(button("resumeCalls"))
        XCTAssertTrue(button("callSettings").present(timeout: 5))
        tap(app.tabBars.buttons["短信"].firstMatch)
        XCTAssertTrue(app.staticTexts["规则已就绪"].firstMatch.present(timeout: 5))
    }
}
