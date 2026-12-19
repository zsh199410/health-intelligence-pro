import XCTest

/// Real simulator navigation and empty states; never injects health readings,
/// camera traces, constitution scores or a successful measurement.
final class PulseBatchTwoTests: XCTestCase {
    private let app = XCUIApplication()
    private func launch(dark: Bool = false, large: Bool = false) {
        continueAfterFailure = false
        app.launchArguments = ["-AppleInterfaceStyle", dark ? "Dark" : "Light", "-resetOnboardingForScreenshots"]
        if large { app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityExtraLarge"] }
        addUIInterruptionMonitor(withDescription: "系统权限弹窗") { alert in
            for name in ["允许", "Allow", "好", "OK"] where alert.buttons[name].exists {
                alert.buttons[name].tap(); return true
            }
            return false
        }
        app.launch()
        let skip = app.buttons["跳过"]
        let deadline = Date().addingTimeInterval(30)
        while (skip.exists && skip.isHittable) == false && Date() < deadline {
            let ok = app.buttons["好的"]
            if ok.exists && ok.isHittable { ok.tap() }
            _ = skip.waitForExistence(timeout: 2)
        }
        XCTAssertTrue(skip.exists && skip.isHittable, "welcome 跳过 button never became hittable")
        skip.tap()
        XCTAssertTrue(app.tabBars.buttons["心脏"].waitForExistence(timeout: 10)); app.tabBars.buttons["心脏"].tap()
        tap("ppg-heart-entry")
        XCTAssertTrue(app.navigationBars["把脉中心"].waitForExistence(timeout: 10))
    }
    private func tap(_ id: String, down: Bool = false) {
        let button = app.buttons[id]
        for _ in 0..<9 {
            if button.exists && button.isHittable { break }
            if down { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(button.waitForExistence(timeout: 10), id)
        XCTAssertTrue(button.isHittable, id)
        button.tap()
    }
    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "pulse-batch2-" + name; attachment.lifetime = .keepAlways; add(attachment)
    }
    private func back(_ title: String) {
        let button = app.navigationBars.buttons[title]
        XCTAssertTrue(button.waitForExistence(timeout: 10)); button.tap()
        XCTAssertTrue(app.navigationBars["把脉中心"].waitForExistence(timeout: 10))
    }
    func testLightQuestionnaireLearningAndManualMap() {
        launch(); shot("dashboard-light")
        tap("pulse-dashboard-standard-constitution")
        XCTAssertTrue(app.navigationBars["九种体质辨识"].waitForExistence(timeout: 10)); shot("constitution-light")
        back("把脉中心")
        tap("pulse-dashboard-knowledge")
        XCTAssertTrue(app.navigationBars["二十八脉"].waitForExistence(timeout: 10)); shot("knowledge-light")
        let float = app.buttons["pulse-knowledge-浮"]
        XCTAssertTrue(float.waitForExistence(timeout: 10)); float.tap()
        XCTAssertTrue(app.navigationBars["浮脉"].waitForExistence(timeout: 10)); shot("teaching-light")
        app.navigationBars.buttons["二十八脉"].tap()
        back("把脉中心")
        tap("pulse-palpation-entry", down: true)
        XCTAssertTrue(app.navigationBars["寸关尺切诊"].waitForExistence(timeout: 10)); shot("palpation-light")
        back("把脉中心")
        tap("pulse-assessment-history", down: true)
        XCTAssertTrue(app.navigationBars["身体报告历史"].waitForExistence(timeout: 10)); shot("history-empty-light")
        back("把脉中心")
        tap("pulse-dashboard-archive", down: true)
        XCTAssertTrue(app.navigationBars["把脉档案"].waitForExistence(timeout: 10)); shot("archive-empty-light")
    }
    func testDarkLargeTextCaptureAndHands() {
        launch(dark: true, large: true); shot("dashboard-dark-large")
        tap("ppg-center-quick-entry")
        XCTAssertTrue(app.navigationBars["指尖脉搏信号"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["ppg-start"].isHittable); shot("capture-dark-large")
        back("把脉中心")
        tap("pulse-dashboard-hand-comparison")
        XCTAssertTrue(app.navigationBars["左右手脉搏对照"].waitForExistence(timeout: 10)); shot("hands-dark-large")
    }
    func testUnavailableCameraShowsHonestBodyReport() {
        launch()
        tap("ppg-center-quick-entry")
        addUIInterruptionMonitor(withDescription: "相机权限") { alert in
            for name in ["Allow", "允许", "OK", "好"] {
                if alert.buttons[name].exists { alert.buttons[name].tap(); return true }
            }
            return false
        }
        tap("ppg-start")
        app.tap()
        tap("pulse-assessment-result")
        XCTAssertTrue(app.navigationBars["身体状态报告"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["本次无有效脉率"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any)["ppg-pulse-result"].exists)
        shot("report-unavailable-light")
    }

}
