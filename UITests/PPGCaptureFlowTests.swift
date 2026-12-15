import XCTest

/// Exercise real navigation and honest idle state without simulating
/// successful medical/optical measurements. Camera results need real hardware.
final class PPGCaptureFlowTests: XCTestCase {
    func testHeartEntryGuideAndReturn() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments += ["-AppleInterfaceStyle", "Light", "-resetOnboardingForScreenshots"]
        addUIInterruptionMonitor(withDescription: "系统权限弹窗") { alert in
            for name in ["允许", "Allow", "好", "OK"] where alert.buttons[name].exists {
                alert.buttons[name].tap(); return true
            }
            return false
        }
        app.launch()
        // Cold-simulator first launch can take >10s to present the
        // welcome sheet; clear interruptions while waiting.
        let skip = app.buttons["跳过"]
        let deadline = Date().addingTimeInterval(30)
        while (skip.exists && skip.isHittable) == false && Date() < deadline {
            let ok = app.buttons["好的"]
            if ok.exists && ok.isHittable { ok.tap() }
            _ = skip.waitForExistence(timeout: 2)
        }
        XCTAssertTrue(skip.exists && skip.isHittable, "welcome 跳过 button never became hittable")
        skip.tap()

        let heart = app.tabBars.buttons["心脏"]
        XCTAssertTrue(heart.waitForExistence(timeout: 10))
        heart.tap()
        let entry = app.buttons["ppg-heart-entry"]
        for _ in 0..<4 {
            if entry.exists && entry.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        XCTAssertTrue(entry.isHittable)
        let heartShot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        heartShot.name = "ppg-p1-heart-entry"
        heartShot.lifetime = .keepAlways
        add(heartShot)

        entry.tap()
        XCTAssertTrue(app.navigationBars["把脉中心"].waitForExistence(timeout: 10))
        let centerShot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        centerShot.name = "pulse-native-dashboard-light"
        centerShot.lifetime = .keepAlways
        add(centerShot)
        // New precision entry is a real destination, not a fake result.
        let precision = app.buttons["ppg-center-precision-entry"]
        for _ in 0..<4 {
            if precision.exists && precision.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(precision.isHittable)
        precision.tap()
        XCTAssertTrue(app.navigationBars["精准把脉"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any)["ppg-pulse-result"].exists)
        let precisionBack = app.navigationBars["精准把脉"].buttons.element(boundBy: 0)
        XCTAssertTrue(precisionBack.waitForExistence(timeout: 10))
        precisionBack.tap()
        XCTAssertTrue(app.navigationBars["把脉中心"].waitForExistence(timeout: 10))
        let quick = app.buttons["ppg-center-quick-entry"]
        for _ in 0..<5 {
            if quick.exists && quick.isHittable { break }
            app.swipeDown()
        }
        XCTAssertTrue(quick.waitForExistence(timeout: 10))
        XCTAssertTrue(quick.isHittable)
        quick.tap()
        XCTAssertTrue(app.navigationBars["指尖脉搏信号"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["ppg-start"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["ppg-stop"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["ppg-pulse-result"].exists)
        let idleShot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        idleShot.name = "ppg-p1-idle"
        idleShot.lifetime = .keepAlways
        add(idleShot)

        let guide = app.buttons["查看完整放置指南"]
        for _ in 0..<5 {
            if guide.exists && guide.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(guide.isHittable)
        guide.tap()
        XCTAssertTrue(app.navigationBars["正确放置手指"].waitForExistence(timeout: 10))
        let next = app.buttons["ppg-guide-next"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        next.tap()
        XCTAssertFalse(app.descendants(matching: .any)["ppg-pulse-result"].exists)
        let guideShot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        guideShot.name = "ppg-two-finger-animated-guide"
        guideShot.lifetime = .keepAlways
        add(guideShot)
        app.buttons["完成"].tap()

        let back = app.navigationBars["指尖脉搏信号"].buttons.element(boundBy: 0)
        XCTAssertTrue(back.waitForExistence(timeout: 10))
        back.tap()
        XCTAssertTrue(app.navigationBars["把脉中心"].waitForExistence(timeout: 10))
        let centerBack = app.navigationBars["把脉中心"].buttons.element(boundBy: 0)
        XCTAssertTrue(centerBack.waitForExistence(timeout: 10))
        centerBack.tap()
        XCTAssertTrue(app.navigationBars["心脏"].waitForExistence(timeout: 10))
    }
}
