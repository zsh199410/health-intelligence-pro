import XCTest

/// Real empty-state navigation. No fake patient waveforms or successful
/// measurements are injected into the app or screenshot artifacts.
///
/// Build 72 hardening: this test intermittently lost its second
/// screenshot (`evidence-unavailable-light`) on the pull_request CI
/// group while the identical commit passed on push, i.e. a timing race,
/// not a missing screen. The old flow (a) tapped the screen centre to
/// trigger the permission interruption monitor — the centre of the
/// capture page is the placement-guide button, so the tap could open
/// the guide sheet and strand the flow; (b) started blind swipe
/// scrolling for the result button immediately, racing the simulator's
/// camera-configure retry backoff (0.8 + 1.6 + 3.2 s before the honest
/// failure lands) plus the permission prompt; and (c) tapped back
/// buttons by title with no existence/hittable wait. The helpers below
/// wait for real terminal states, trigger the monitor on the navigation
/// bar instead of page content, and scroll in small settled steps.
/// Assertions and screenshot names are unchanged; the gate is not
/// weakened.
final class PulseBatchThreeTests: XCTestCase {
    private let app = XCUIApplication()

    // MARK: - Settled scrolling / tapping helpers

    /// One gentle drag. Full `swipeUp()`/`swipeDown()` gestures overshoot
    /// small targets and leave the scroll view decelerating while the
    /// next hittable check runs, which is how the old helper lost
    /// elements that were on screen.
    private func drag(up: Bool) {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.72 : 0.38))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.42 : 0.68))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    private func waitHittable(_ element: XCUIElement, timeout: TimeInterval) -> Bool {
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND hittable == true"),
            object: element)
        return XCTWaiter.wait(for: [ready], timeout: timeout) == .completed
    }

    /// Scroll until `element` is hittable. Direction is chosen from the
    /// element's real position when it exists; `preferDown` only breaks
    /// the tie while the element is not yet in the hierarchy (e.g. the
    /// quick entry sits above the retained scroll offset when returning
    /// from the history stack). Returns false after a bounded number of
    /// settled steps instead of swiping blindly.
    @discardableResult
    private func scrollToHittable(_ element: XCUIElement, preferDown: Bool = false,
                                  maxSteps: Int = 18) -> Bool {
        for _ in 0..<maxSteps {
            if element.exists && element.isHittable { return true }
            if element.exists {
                let window = app.windows.firstMatch.frame
                let midY = element.frame.midY
                if midY > window.maxY * 0.88 {
                    drag(up: true)
                } else if midY < window.maxY * 0.14 {
                    drag(up: false)
                } else if waitHittable(element, timeout: 1.5) {
                    return true
                } else {
                    // On screen but covered (bottom bar / tab bar) or
                    // still settling: nudge content up once.
                    drag(up: true)
                }
            } else {
                drag(up: !preferDown)
            }
            _ = waitHittable(element, timeout: 1.0)
        }
        return element.exists && element.isHittable
    }

    private func tap(_ id: String, down: Bool = false) {
        let target = app.buttons[id]
        // Wait for the element to exist before scrolling for it. Scrolling
        // for a not-yet-existing element (e.g. ppg-start while the push
        // from 把脉中心 has not landed, or after a quick-entry tap that
        // missed during scroll deceleration) drags the wrong page 18
        // times and ends in "No matches found" instead of waiting for
        // the destination page. Existence first, then settled scrolling.
        XCTAssertTrue(target.waitForExistence(timeout: 15),
                      "\(id) never appeared")
        XCTAssertTrue(target.isEnabled, id)
        if scrollToHittable(target, preferDown: down),
           waitHittable(target, timeout: 5) {
            target.tap()
        } else {
            // Element exists but hittable never settles (retained scroll
            // offset / DragGesture on the link): tap its real centre.
            XCTAssertTrue(target.exists, "\(id) vanished before tap")
            let f = target.frame
            let w = app.windows.firstMatch.frame
            let x = min(max(f.midX, w.minX + 8), w.maxX - 8)
            let y = min(max(f.midY, w.minY + w.height * 0.12), w.maxY - w.height * 0.08)
            app.coordinate(withNormalizedOffset: CGVector(dx: x / w.width, dy: y / w.height)).tap()
        }
    }

    /// Back navigation: prefer the titled back button, but never tap it
    /// before it exists and is hittable, and fall back to the first
    /// navigation-bar button if the system renders a generic label.
    private func tapBack(_ title: String) {
        let titled = app.navigationBars.buttons[title]
        if titled.waitForExistence(timeout: 5), scrollToHittable(titled, maxSteps: 2) {
            titled.tap()
            return
        }
        let first = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(first.waitForExistence(timeout: 10), "back button for \(title)")
        XCTAssertTrue(waitHittable(first, timeout: 10), "back button for \(title)")
        first.tap()
    }

    /// Interruption monitors only fire while the test interacts with the
    /// app. Tap the navigation-bar centre (title area, no controls)
    /// instead of the screen centre, which on the capture page is the
    /// placement-guide button and could open its sheet mid-flow.
    private func triggerInterruptionMonitor() {
        let navBar = app.navigationBars.firstMatch
        if navBar.exists {
            navBar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap()
        }
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "pulse-batch3-" + name; attachment.lifetime = .keepAlways; add(attachment)
    }

    func testComparisonEmptyStateAndRejectedEvidenceReview() {
        continueAfterFailure = false
        app.launchArguments = ["-AppleInterfaceStyle", "Light", "-resetOnboardingForScreenshots"]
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
        tap("ppg-heart-entry"); tap("pulse-assessment-history")
        XCTAssertTrue(app.navigationBars["身体报告历史"].waitForExistence(timeout: 10))
        tap("pulse-report-compare")
        XCTAssertTrue(app.navigationBars["历史报告对比"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["请选择两份不同日期的报告"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["较新报告"].exists)
        XCTAssertTrue(app.staticTexts["较早报告"].exists)
        shot("comparison-empty-light")

        tapBack("身体报告历史")
        XCTAssertTrue(app.navigationBars["身体报告历史"].waitForExistence(timeout: 10))
        tapBack("把脉中心")
        XCTAssertTrue(app.buttons["ppg-center-quick-entry"].waitForExistence(timeout: 10),
                      "quick entry must exist after returning to 把脉中心")
        // The quick entry sits at the top of 把脉中心 while this flow
        // returns from the history stack with a retained scroll offset,
        // so its tap can land while the scroll view is still settling
        // and miss the NavigationLink entirely. Other suites wait for
        // the capture page's navigation bar after this tap; this one
        // went straight for ppg-start, which does not exist until the
        // push lands. Wait for the destination, re-tapping the entry
        // once if the first tap missed, before touching ppg-start.
        var entered = false
        for _ in 0..<4 where !entered {
            tap("ppg-center-quick-entry", down: true)
            entered = app.navigationBars["指尖脉搏信号"].waitForExistence(timeout: 8)
        }
        XCTAssertTrue(entered, "capture page never appeared after quick entry")
        XCTAssertTrue(app.buttons["ppg-start"].waitForExistence(timeout: 15),
                      "ppg-start never appeared on capture page")
        addUIInterruptionMonitor(withDescription: "相机权限") { alert in
            for name in ["Allow", "允许", "OK", "好"] where alert.buttons[name].exists { alert.buttons[name].tap(); return true }
            return false
        }
        tap("ppg-start")

        // In the simulator there is no camera: start must fail honestly
        // into the rejected-evidence report, not hang in idle. That path
        // is not instant — permission prompt first, then the configure
        // retry backoff (0.8 + 1.6 + 3.2 s) before the failure state —
        // so wait for a real terminal state (result entry or retry
        // button) instead of racing it with blind swipes. Periodically
        // interact so the permission interruption monitor can fire.
        let result = app.buttons["pulse-assessment-result"]
        let retry = app.buttons["ppg-retry"]
        let start = app.buttons["ppg-start"]
        let terminalDeadline = Date().addingTimeInterval(60)
        var retriedStart = false
        var lastMonitorTrigger = Date.distantPast
        while !result.exists && Date() < terminalDeadline {
            if Date().timeIntervalSince(lastMonitorTrigger) > 2 {
                triggerInterruptionMonitor()
                lastMonitorTrigger = Date()
            }
            if retry.exists {
                // Terminal failure reached; the result entry is published
                // with the same state change, give it a bounded wait.
                _ = result.waitForExistence(timeout: 10)
                break
            }
            if !retriedStart, start.exists, start.isHittable, start.isEnabled,
               Date() > terminalDeadline.addingTimeInterval(-45) {
                // The permission alert swallowed the first tap and the
                // page is still idle after 15 s: tap start once more.
                start.tap()
                retriedStart = true
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        XCTAssertTrue(result.waitForExistence(timeout: 15),
                      "rejected-evidence result entry never appeared after start")
        tap("pulse-assessment-result")

        XCTAssertTrue(app.navigationBars["身体状态报告"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["本次无有效脉率"].waitForExistence(timeout: 15))
        // Detail panels fold under 详细依据; expand before asserting.
        let detail = app.buttons["详细依据"]
        XCTAssertTrue(detail.waitForExistence(timeout: 15), "详细依据 disclosure")
        XCTAssertTrue(scrollToHittable(detail), "详细依据 never became hittable")
        detail.tap()
        // The measured-state panel exists independently of survey completion.
        let measured = app.staticTexts["pulse-measured-state-first"]
        XCTAssertTrue(measured.waitForExistence(timeout: 15),
                      "Measured-state report must not require questionnaire completion")
        XCTAssertTrue(scrollToHittable(measured), "measured-state panel never became hittable")
        let explanation = app.staticTexts["本次未形成有效光学证据；可继续查看独立健康记录与问卷。"]
        XCTAssertTrue(explanation.waitForExistence(timeout: 15), "evidence-unavailable explanation")
        XCTAssertTrue(scrollToHittable(explanation), "explanation never became hittable")
        shot("evidence-unavailable-light")
    }
}
