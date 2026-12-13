import XCTest
@testable import HealthCore

final class PulseCarePlanTests: XCTestCase {
    private let tendencies = ["平和质", "气虚质", "阳虚质", "阴虚质", "痰湿质",
                              "湿热质", "血瘀质", "气郁质", "特禀质"]

    func testEveryTendencyHasCarePlanAndRedFlags() {
        for name in tendencies {
            let result = PulseCarePlan.generate(.init(
                primaryTendency: name, confidenceText: "倾向可信度：中。",
                reasonCount: 3, questionnaireDone: true, historyCount: 5,
                rate: 72, intervalCV: 0.04, sleepHours: 7.5, steps: 8000))
            XCTAssertEqual(result.careSections.count, 4, name)
            for section in result.careSections {
                XCTAssertFalse(section.items.isEmpty, name + section.title)
            }
            XCTAssertFalse(result.stateItems.isEmpty, name)
            XCTAssertFalse(result.retestItems.isEmpty, name)
            XCTAssertTrue(result.redFlagItems.contains { $0.contains("120") }, name)
            XCTAssertTrue(result.textLines.first?.contains("非诊断") == true, name)
        }
    }

    func testNoMedicationNamesOrDiagnosisAssertions() {
        let banned = ["确诊", "患有", "服用", "剂量", "处方药", "阿司匹林", "二甲双胍",
                      "布洛芬", "中药方", "汤剂", "针灸治疗"]
        for name in tendencies {
            let text = PulseCarePlan.generate(.init(
                primaryTendency: name, rate: 96, intervalCV: 0.12,
                hrvSDNN: 18, oxygenSaturation: 92, sleepHours: 5.5, steps: 2000))
                .textLines.joined(separator: "\n")
            for word in banned {
                XCTAssertFalse(text.contains(word), name + " contains " + word)
            }
        }
    }

    func testStateItemsTraceMeasuredValues() {
        let result = PulseCarePlan.generate(.init(
            primaryTendency: "痰湿质", secondaryTendency: "气虚质",
            confidenceText: "倾向可信度：中低，补齐手表数据后更准。",
            reasonCount: 4, rate: 96, intervalCV: 0.12,
            hrvSDNN: 18, oxygenSaturation: 92, sleepHours: 5.5, steps: 2000))
        let joined = result.stateItems.joined(separator: "\n")
        XCTAssertTrue(joined.contains("痰湿质"))
        XCTAssertTrue(joined.contains("96"))
        XCTAssertTrue(joined.contains("5.5"))
        XCTAssertTrue(joined.contains("92"))
        XCTAssertFalse(result.accuracyItems.isEmpty)
    }

    func testMissingDataAsksForMoreMeasurements() {
        let result = PulseCarePlan.generate(.init())
        XCTAssertTrue(result.stateItems.first?.contains("没有有效脉率") == true)
        XCTAssertTrue(result.accuracyItems.contains { $0.contains("问卷") })
        XCTAssertTrue(result.accuracyItems.contains { $0.contains("3 次") })
        XCTAssertEqual(result.careSections.count, 4)
    }
}
