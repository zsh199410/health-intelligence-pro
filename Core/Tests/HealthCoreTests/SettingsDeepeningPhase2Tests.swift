import XCTest
@testable import HealthCore

final class SettingsDeepeningPhase2Tests: XCTestCase {

    func testDefaultGoals() {
        let goals = CustomGoals()
        XCTAssertTrue(goals.isDefault)
        XCTAssertEqual(goals.sleepText, "8 小时")
        XCTAssertTrue(goals.summaryText.contains("默认参考目标"))
        XCTAssertTrue(goals.summaryText.contains("不是医嘱"))
    }

    func testGoalClamping() {
        let goals = CustomGoals(sleepMinutes: 60, steps: 99999, activeEnergyKcal: 0)
        XCTAssertEqual(goals.sleepMinutes, 240)
        XCTAssertEqual(goals.steps, 30000)
        XCTAssertEqual(goals.activeEnergyKcal, 50)
        XCTAssertFalse(goals.isDefault)
    }

    func testCustomGoalSummary() {
        let goals = CustomGoals(sleepMinutes: 450, steps: 10000, activeEnergyKcal: 500)
        XCTAssertEqual(goals.sleepText, "7 小时 30 分钟")
        XCTAssertTrue(goals.summaryText.contains("步数 10000 步"))
        XCTAssertTrue(goals.summaryText.contains("只存本机"))
    }

    func testTodayGoalsUseCustomGoals() {
        let goals = CustomGoals(sleepMinutes: 420, steps: 10000, activeEnergyKcal: 500)
        let progress = TodayDeepening.todayGoals(
            sleepMinutes: 420, steps: 5000, activeEnergy: 250, goals: goals)
        XCTAssertEqual(progress.count, 3)
        XCTAssertEqual(progress[0].fraction ?? -1, 1.0, accuracy: 0.001)
        XCTAssertEqual(progress[1].fraction ?? -1, 0.5, accuracy: 0.001)
        XCTAssertEqual(progress[2].fraction ?? -1, 0.5, accuracy: 0.001)
    }

    func testMetricUnitsPreview() {
        let prefs = UnitPreferences()
        XCTAssertTrue(prefs.isMetricDefault)
        XCTAssertTrue(prefs.previewText.contains("5 公里 = 5 公里"))
        XCTAssertTrue(prefs.previewText.contains("不是你的数据"))
        XCTAssertTrue(prefs.summaryText.contains("公制"))
    }

    func testImperialConversions() {
        let prefs = UnitPreferences(distance: .mile, weight: .pound,
                                    temperature: .fahrenheit)
        XCTAssertFalse(prefs.isMetricDefault)
        XCTAssertEqual(prefs.distanceValue(kilometers: 5), 3.106855, accuracy: 0.0001)
        XCTAssertEqual(prefs.weightValue(kilograms: 60), 132.2772, accuracy: 0.0001)
        XCTAssertEqual(prefs.temperatureValue(celsius: 36.5), 97.7, accuracy: 0.0001)
        XCTAssertTrue(prefs.previewText.contains("3.1 英里"))
        XCTAssertTrue(prefs.previewText.contains("132.3 磅"))
        XCTAssertTrue(prefs.previewText.contains("97.7 华氏度"))
        XCTAssertTrue(prefs.summaryText.contains("仍按原单位显示"))
    }

    func testMixedUnits() {
        let prefs = UnitPreferences(distance: .mile)
        XCTAssertFalse(prefs.isMetricDefault)
        XCTAssertEqual(prefs.weightValue(kilograms: 60), 60, accuracy: 0.0001)
        XCTAssertEqual(prefs.temperatureValue(celsius: 36.5), 36.5, accuracy: 0.0001)
        XCTAssertTrue(prefs.summaryText.contains("距离用英里"))
        XCTAssertTrue(prefs.summaryText.contains("体重用公斤"))
    }
}
