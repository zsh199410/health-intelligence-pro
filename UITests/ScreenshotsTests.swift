import XCTest

/// Screenshot gate for Issue #1 (7/7 visual acceptance).
/// Seven pages x three display modes = 21 screenshots:
/// welcome, today, settings, sleep, heart, records, report
/// each in light, dark and extra-large text.
/// The simulator has no HealthKit data, so every page shows its honest
/// empty state ("—" / "暂无记录"); no sample data is ever manufactured.
/// Screenshots are XCTAttachments (lifetime .keepAlways) so they land in
/// the .xcresult bundle; CI exports them as plain PNGs.
/// The test also taps through the real navigation (skip onboarding, open
/// Settings, open a metric detail page and go back) so a dead button or
/// a broken push fails the run instead of silently screenshotting.
final class ScreenshotsTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testLightScreenshots() {
        launch(light: true, largeText: false)
        captureAllPages(prefix: "light")
    }

    func testDarkScreenshots() {
        launch(light: false, largeText: false)
        captureAllPages(prefix: "dark")
    }

    func testLargeTextScreenshots() {
        launch(light: true, largeText: true)
        captureAllPages(prefix: "large-text")
    }

    /// Build 32 task ① (GPT review of PR #36): the Today sleep card
    /// goal line, rendered from the screenshot fixture (last night
    /// 468 of a 480 target -> "短缺 12 分钟"). The fixture only proves
    /// layout in the simulator, never real-device evidence.
    func testTodaySleepCardGoalLine() {
        launch(light: true, largeText: false, extraArguments: ["-todaySleepFixtureForScreenshots"])
        assertTodaySleepGoalLine()
        capture("today-sleep-card", prefix: "light")
    }

    func testTodaySleepCardGoalLineLargeText() {
        launch(light: true, largeText: true, extraArguments: ["-todaySleepFixtureForScreenshots"])
        assertTodaySleepGoalLine()
        capture("today-sleep-card", prefix: "large-text")
    }

    private func assertTodaySleepGoalLine() {
        let skip = app.buttons["跳过"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()
        XCTAssertTrue(app.staticTexts["读懂身体的每一天"].waitForExistence(timeout: 10))
        // The sleep module sits below the vitals section; scroll it
        // into view. Modules are a plain VStack (not lazy), so the
        // goal line is in the tree once the page is built — `exists`
        // is true before any scrolling and must not end the loop.
        // Scroll until the line is actually hittable (inside the
        // visible scroll area, clear of the tab bar), then assert
        // visibility, not mere existence, before capturing.
        let goalLine = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '短缺 12 分钟'")).firstMatch
        for _ in 0..<8 {
            if goalLine.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(goalLine.isHittable, "today sleep card goal line not visible")
    }

    func testPPGIdleScreenshot() {
        launch(light: true, largeText: false)
        let skip = app.buttons["跳过"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()
        let settings = app.buttons["设置与隐私"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        XCTAssertTrue(app.navigationBars["设置与隐私"].waitForExistence(timeout: 10))
        let ppg = app.buttons["指尖脉搏信号采集"]
        for _ in 0..<5 {
            if ppg.exists && ppg.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(ppg.isHittable)
        ppg.tap()
        XCTAssertTrue(app.navigationBars["指尖脉搏信号"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["开始采集"].waitForExistence(timeout: 10))
        // The placement diagram (320x400) pushes the status line below the
        // fold in this Form; off-screen Form rows are not in the
        // accessibility tree, so scroll the status line into view first.
        for _ in 0..<5 {
            if app.staticTexts["采集状态，等待开始采集"].exists { break }
            app.swipeUp()
        }
        XCTAssertTrue(app.staticTexts["采集状态，等待开始采集"].waitForExistence(timeout: 10))
        // Scroll back to the top so the ppg-idle shot still shows the
        // diagram and the guide section, not only the scrolled tail.
        app.swipeDown()
        capture("ppg-idle", prefix: "light")
        // The guide sheet opens from the "放置示意图" button below the
        // status line; scroll it into view, open it and dismiss it.
        let guideButton = app.buttons["放置示意图"]
        for _ in 0..<5 {
            if guideButton.exists && guideButton.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(guideButton.isHittable)
        guideButton.tap()
        XCTAssertTrue(app.navigationBars["正确放置手指"].waitForExistence(timeout: 5))
        app.buttons["完成"].tap()
        for _ in 0..<3 {
            if app.buttons["开始采集"].exists { break }
            app.swipeDown()
        }
        XCTAssertTrue(app.buttons["开始采集"].waitForExistence(timeout: 5))
    }

    func testECGCenterAndTrendLibraryOpenWithoutMeasurements() {
        launch(light: true, largeText: false)
        let skip = app.buttons["跳过"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()

        tapTab("心脏")
        let ecg = app.buttons["ecg-center-entry"]
        XCTAssertTrue(ecg.waitForExistence(timeout: 10))
        ecg.tap()
        XCTAssertTrue(app.navigationBars["心电中心"].waitForExistence(timeout: 10))

        tapTab("健康库")
        let trends = app.buttons["健康趋势卡片"]
        XCTAssertTrue(trends.waitForExistence(timeout: 10))
        trends.tap()
        XCTAssertTrue(app.navigationBars["健康趋势卡片"].waitForExistence(timeout: 10))
    }

    func testBuild26UpdateCenterOpens() {
        launch(light: true, largeText: false)
        let skip = app.buttons["跳过"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()
        let settings = app.buttons["设置与隐私"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        XCTAssertTrue(app.navigationBars["设置与隐私"].waitForExistence(timeout: 10))
        // The About section sits below the fold in the settings Form.
        let entry = app.buttons["update-center-entry"]
        for _ in 0..<5 {
            if entry.exists && entry.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(entry.isHittable)
        entry.tap()
        XCTAssertTrue(app.navigationBars["检查更新"].waitForExistence(timeout: 10))
        let check = app.buttons["update-center-check-button"]
        XCTAssertTrue(check.waitForExistence(timeout: 10))
        check.tap()
        XCTAssertTrue(app.staticTexts["有新版本"].waitForExistence(timeout: 10))
        let download = app.buttons["update-center-download-button"]
        XCTAssertTrue(download.waitForExistence(timeout: 10))
        download.tap()
        XCTAssertTrue(app.staticTexts["完整性校验通过"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["分享至 LCsign"].exists)
        capture("update-center", prefix: "light")
    }

    func testBuild26RecoveryPageOpens() {
        launch(light: true, largeText: false)
        let skip = app.buttons["跳过"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()

        tapTab("心脏")
        let entry = app.buttons["cardiovascular-recovery-entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        entry.tap()
        XCTAssertTrue(app.navigationBars["心血管恢复"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["运动后一分钟心率恢复"].waitForExistence(timeout: 10))
        // The simulator has no HealthKit data, so the rewired trend section
        // shows its honest empty state and no stale banner.
        XCTAssertTrue(app.staticTexts["暂无可显示的趋势"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["过期数据"].exists)
        capture("recovery", prefix: "light")
    }

    func testBuild26SleepHistoryOpens() {
        launch(light: true, largeText: false)
        let skip = app.buttons["跳过"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()

        tapTab("睡眠")
        XCTAssertTrue(app.navigationBars["睡眠健康"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["近 7 日睡眠时长"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["睡眠时间规律"].waitForExistence(timeout: 10))
        capture("sleep-history", prefix: "light")
    }

    func testBuild27StressPageOpens() {
        // The Today stress module is not rendered in the simulator
        // (no HealthKit data, so the page shows the permission card),
        // so open the page through the screenshot launch argument
        // instead of tapping the module card.
        launch(light: true, largeText: false, extraArguments: ["-openStressPageForScreenshots"])
        // #281: both stress tests timed out on the skip button (10s).
        // The page hook fires as soon as Today appears, so if onboarding
        // was already complete the app may open straight onto the page
        // with no skip button at all. Tap it only when it shows up.
        let skip = app.buttons["跳过"]
        if skip.waitForExistence(timeout: 20) {
            skip.tap()
        }
        XCTAssertTrue(app.navigationBars["压力"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["连接 Apple 健康"].waitForExistence(timeout: 10))
        capture("stress", prefix: "light")
    }

    func testBuild27RecoveryPageOpens() {
        launch(light: true, largeText: false)
        let skip = app.buttons["跳过"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()

        tapTab("心脏")
        let entry = app.buttons["autonomic-recovery-entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 10))
        entry.tap()
        XCTAssertTrue(app.navigationBars["恢复基线"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["心率变异性（HRV）与静息心率相对个人基线的位置"].waitForExistence(timeout: 10))
        capture("recovery-baseline", prefix: "light")
    }

    func testBuild27EnergyPageOpens() {
        // The Today energy module is not rendered in the simulator
        // (no HealthKit data), so open the page through the screenshot
        // launch argument instead of tapping the module card.
        launch(light: true, largeText: false, extraArguments: ["-openEnergyPageForScreenshots"])
        let skip = app.buttons["跳过"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()
        XCTAssertTrue(app.navigationBars["身体能量"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["精力与疲劳，是你自己的记录"].waitForExistence(timeout: 10))
        capture("energy", prefix: "light")
    }

    func testBuild30EnergyEntryTimeShowsAfterRating() {
        // Build 31 (GPT 7301487284): this test must not skip its core
        // assertions. The rating section renders in the simulator once
        // the recovery journal loads (HealthKit queries return empty
        // data without error), so the score button must exist; a missing
        // button is a failure, not a vacuous pass.
        launch(light: true, largeText: false, extraArguments: ["-openEnergyPageForScreenshots"])
        let skip = app.buttons["跳过"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()
        XCTAssertTrue(app.navigationBars["身体能量"].waitForExistence(timeout: 10))
        let scoreButton = app.buttons["精力5分"]
        XCTAssertTrue(scoreButton.waitForExistence(timeout: 10))
        scoreButton.tap()
        let entryTime = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '录入时间'")).firstMatch
        XCTAssertTrue(entryTime.waitForExistence(timeout: 10))
    }

    func testBuild31EnergyDeleteRestoresUnratedState() {
        // Build 31: after deleting today's energy rating, the page must
        // show the unrated state again and no entry time. The value
        // shown always comes from the store, never from optimistic
        // local state.
        launch(light: true, largeText: false, extraArguments: ["-openEnergyPageForScreenshots"])
        let skip = app.buttons["跳过"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()
        XCTAssertTrue(app.navigationBars["身体能量"].waitForExistence(timeout: 10))
        let scoreButton = app.buttons["精力5分"]
        XCTAssertTrue(scoreButton.waitForExistence(timeout: 10))
        scoreButton.tap()
        let entryTime = app.staticTexts.matching(NSPredicate(format: "label CONTAINS '录入时间'")).firstMatch
        XCTAssertTrue(entryTime.waitForExistence(timeout: 10))
        let deleteButton = app.buttons["删除今日精力评分"]
        XCTAssertTrue(deleteButton.waitForExistence(timeout: 10))
        deleteButton.tap()
        XCTAssertTrue(app.staticTexts["未记录"].waitForExistence(timeout: 10))
        XCTAssertFalse(entryTime.waitForExistence(timeout: 5))
    }

    func testBuild27SleepGoalOpens() {
        launch(light: true, largeText: false)
        let skip = app.buttons["跳过"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()

        tapTab("睡眠")
        XCTAssertTrue(app.staticTexts["睡眠目标与短缺"].waitForExistence(timeout: 10))
        capture("sleep-goal", prefix: "light")
    }

    func testBuild27TrainingLoadPageOpens() {
        // The Today load module is not rendered in the simulator
        // (no HealthKit data), so open the page through the screenshot
        // launch argument instead of tapping the module card.
        launch(light: true, largeText: false, extraArguments: ["-openTrainingLoadPageForScreenshots"])
        let skip = app.buttons["跳过"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()
        XCTAssertTrue(app.navigationBars["运动负荷"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["训练负荷来自真实训练与你的主观用力评分（RPE）"].waitForExistence(timeout: 10))
        capture("training-load", prefix: "light")
    }

    func testBuild27DarkStressPageOpens() {
        launch(light: false, largeText: false, extraArguments: ["-openStressPageForScreenshots"])
        // Same skip-button resilience as testBuild27StressPageOpens (#281).
        let skip = app.buttons["跳过"]
        if skip.waitForExistence(timeout: 20) {
            skip.tap()
        }
        XCTAssertTrue(app.navigationBars["压力"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["连接 Apple 健康"].waitForExistence(timeout: 10))
        capture("stress", prefix: "dark")
    }

    func testBuild27LargeTextRecoveryPageOpens() {
        launch(light: true, largeText: true)
        let skip = app.buttons["跳过"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        skip.tap()

        tapTab("心脏")
        let entry = app.buttons["autonomic-recovery-entry"]
        for _ in 0..<5 {
            if entry.exists && entry.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(entry.isHittable)
        entry.tap()
        XCTAssertTrue(app.navigationBars["恢复基线"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["心率变异性（HRV）与静息心率相对个人基线的位置"].waitForExistence(timeout: 10))
        capture("recovery-baseline", prefix: "large-text")
    }

    private func launch(light: Bool, largeText: Bool, extraArguments: [String] = []) {
        app = XCUIApplication()
        // Force the app process into light/dark via launch argument.
        // XCUIDevice.shared.appearance is an async simulator-level change
        // that did not reach the app in CI (#43/#48: dark and large-text
        // shots were pixel-identical to light, 0.05%/0.03% diff).
        // -AppleInterfaceStyle is applied at process launch, deterministic.
        app.launchArguments += ["-AppleInterfaceStyle", light ? "Light" : "Dark"]
        // Reset onboarding so every mode starts at the welcome screen.
        app.launchArguments += ["-resetOnboardingForScreenshots"]
        app.launchArguments += extraArguments
        if largeText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName",
                                    "UICTContentSizeCategoryAccessibilityExtraLarge"]
        }
        app.launch()
    }

    private func captureAllPages(prefix: String) {
        // 1/7 welcome (first-launch screen).
        XCTAssertTrue(app.staticTexts["读懂健康，从真实数据开始"].waitForExistence(timeout: 10))
        capture("welcome", prefix: prefix)
        app.buttons["跳过"].tap()

        // 2/7 today.
        XCTAssertTrue(app.staticTexts["读懂身体的每一天"].waitForExistence(timeout: 10))
        capture("today", prefix: prefix)

        // 3/7 settings (gear on Today, dismissed with 完成).
        app.buttons["设置与隐私"].tap()
        XCTAssertTrue(app.staticTexts["设置与隐私"].waitForExistence(timeout: 10))
        capture("settings", prefix: prefix)
        app.buttons["完成"].tap()
        XCTAssertTrue(app.staticTexts["读懂身体的每一天"].waitForExistence(timeout: 10))

        // 4/7 sleep.
        tapTab("睡眠")
        XCTAssertTrue(app.staticTexts["睡眠，是身体的修复时间"].waitForExistence(timeout: 10))
        capture("sleep", prefix: prefix)

        // 5/7 heart.
        tapTab("心脏")
        XCTAssertTrue(app.staticTexts["心脏健康"].waitForExistence(timeout: 10))
        capture("heart", prefix: prefix)

        // 6/7 records. The page is a List: rows below the fold (such as
        // "暂无笔记" at the bottom) are not in the accessibility tree
        // until scrolled to, so assert on the top of the page instead —
        // the navigation title and the first section's button.
        tapTab("健康库")
        XCTAssertTrue(app.staticTexts["健康数据库"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["录入血压、血糖或体重"].waitForExistence(timeout: 10))
        capture("records", prefix: prefix)

        // 7/7 report.
        tapTab("报告")
        XCTAssertTrue(app.staticTexts["把每一次记录，变成更清晰的理解"].waitForExistence(timeout: 10))
        capture("report", prefix: prefix)

        // Button-tap evidence: back on Today, open Settings and return.
        // The assertions are the proof (no extra screenshot).
        // NOTE (#61 root cause): the metric tile CANNOT exist in the
        // simulator. TodayView.stateContent only renders
        // modulesSection/vitalsSection/insightsSection in its final
        // else branch, which requires hasNoData == false — and the
        // simulator has no HealthKit data, so readings are empty and
        // the page shows the permission card / empty state instead.
        // Six straight CI failures (#55–#61) proved this: no hierarchy
        // snapshot ever contained "核心生命体征", no scroll method
        // (app.swipeUp, scrollView.swipeUp, coordinate drag) could
        // reach a section that is never built, and the eager-grid
        // change did not help because the whole section is gated.
        // Tile navigation is verified on a real device (which has real
        // HealthKit data), not here. In the simulator, prove the app
        // is interactive by opening Settings from the toolbar and
        // returning.
        tapTab("今日")
        XCTAssertTrue(app.staticTexts["读懂身体的每一天"].waitForExistence(timeout: 10))
        let settingsButton = app.buttons["设置与隐私"]
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 10), "settings button missing")
        settingsButton.tap()
        XCTAssertTrue(app.staticTexts["设置与隐私"].waitForExistence(timeout: 10), "settings sheet missing")
        app.buttons["完成"].tap()
        XCTAssertTrue(app.staticTexts["读懂身体的每一天"].waitForExistence(timeout: 10))
    }

    private func tapTab(_ label: String) {
        // In large-text mode a tap can miss the tab bar item and leave
        // the previous tab selected (#62: 健康库 never switched, the
        // page stayed on 心脏 while "健康数据库" timed out), so retry
        // the tap until the tab reports selected. Tapping an
        // already-selected tab is a no-op, so extra taps are harmless;
        // the caller's content assertion still decides the outcome if
        // the switch never lands.
        // NOTE (#27 root cause): ReportView's period Picker also exposes a
        // "今日" button, so a global app.buttons[label] query matches two
        // elements and the tap fails ("Multiple matching elements found").
        // Scope the query to the tab bar; never use firstMatch to paper
        // over the duplicate.
        for _ in 0..<3 {
            let tab = app.tabBars.buttons[label]
            XCTAssertTrue(tab.waitForExistence(timeout: 10), "tab \(label) missing")
            tab.tap()
            Thread.sleep(forTimeInterval: 1)
            if app.tabBars.buttons[label].isSelected {
                return
            }
        }
    }

    private func capture(_ page: String, prefix: String) {
        Thread.sleep(forTimeInterval: 1)
        // Full device screen, not just the app window: the visual gate
        // needs the true complete screen (status bar included). An
        // app.screenshot() capture came back 960x1440 on CI — not the
        // iPhone 17 Pro full screen (1206x2622) — with a black top area
        // and content clipped at the right edge, so it cannot stand as
        // 7/7 evidence. XCUIScreen captures the whole screen buffer.
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "\(prefix)-\(page)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
