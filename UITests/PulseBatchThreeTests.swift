import XCTest

/// Real empty-state navigation. No fake patient waveforms or successful
/// measurements are injected into the app or screenshot artifacts.
final class PulseBatchThreeTests: XCTestCase {
    private let app = XCUIApplication()
    private func tap(_ id: String, down: Bool = false) {
        let target = app.buttons[id]
        for _ in 0..<10 {
            if target.exists && target.isHittable { break }
            if down { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(target.waitForExistence(timeout: 10), id)
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true AND hittable == true"), object: target)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed, id)
        XCTAssertTrue(target.isEnabled, id)
        XCTAssertTrue(target.isHittable, id); target.tap()
    }
    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "pulse-batch3-" + name; attachment.lifetime = .keepAlways; add(attachment)
    }
    func testComparisonEmptyStateAndRejectedEvidenceReview() {
        continueAfterFailure = false
        app.launchArguments = ["-AppleInterfaceStyle", "Light", "-resetOnboardingForScreenshots"]
        app.launch()
        XCTAssertTrue(app.buttons["跳过"].waitForExistence(timeout: 10)); app.buttons["跳过"].tap()
        XCTAssertTrue(app.tabBars.buttons["心脏"].waitForExistence(timeout: 10)); app.tabBars.buttons["心脏"].tap()
        tap("ppg-heart-entry"); tap("pulse-assessment-history")
        XCTAssertTrue(app.navigationBars["身体报告历史"].waitForExistence(timeout: 10))
        tap("pulse-report-compare")
        XCTAssertTrue(app.navigationBars["历史报告对比"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["请选择两份不同日期的报告"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["较新报告"].exists)
        XCTAssertTrue(app.staticTexts["较早报告"].exists)
        shot("comparison-empty-light")
        app.navigationBars.buttons["身体报告历史"].tap()
        app.navigationBars.buttons["把脉中心"].tap()
        tap("ppg-center-quick-entry", down: true)
        addUIInterruptionMonitor(withDescription: "相机权限") { alert in
            for name in ["Allow", "允许", "OK", "好"] where alert.buttons[name].exists { alert.buttons[name].tap(); return true }
            return false
        }
        tap("ppg-start")
        // A specific, inert navigation target handles a camera-permission
        // interruption without sending an unscoped tap to a zero-sized window.
        app.navigationBars["指尖脉搏信号"].tap()
        let began = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["ppg-start"])
        XCTAssertEqual(XCTWaiter.wait(for: [began], timeout: 10), .completed, "Single start tap must leave idle before seeking a report")
        tap("pulse-assessment-result")
        XCTAssertTrue(app.navigationBars["身体状态报告"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["本次无有效脉率"].waitForExistence(timeout: 10))
        // Detail panels fold under 详细依据; expand before asserting.
        let detail = app.buttons["详细依据"]
        for _ in 0..<5 {
            if detail.exists && detail.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(detail.waitForExistence(timeout: 10)); detail.tap()
        // The measured-state panel exists independently of survey completion.
        let measured = app.staticTexts["pulse-measured-state-first"]
        for _ in 0..<5 {
            if measured.exists && measured.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(measured.exists && measured.isHittable, "Measured-state report must not require questionnaire completion")
        let explanation = app.staticTexts["本次未形成有效光学证据；可继续查看独立健康记录与问卷。"]
        for _ in 0..<8 {
            if explanation.exists && explanation.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(explanation.exists); XCTAssertTrue(explanation.isHittable)
        shot("evidence-unavailable-light")
    }
}
