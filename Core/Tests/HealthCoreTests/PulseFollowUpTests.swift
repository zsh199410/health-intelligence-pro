import XCTest
@testable import HealthCore

final class PulseFollowUpTests: XCTestCase {
    private var fullInputs: PulseInterpretation.Inputs {
        .init(rate: 76, intervalCV: 0.04,
              tendencyPrimary: "气虚质", tendencySecondary: "阳虚质",
              tendencyScore: 62,
              tendencyReasons: ["脉率 76 次/分", "波形振幅偏弱"],
              tendencyConfidence: "可信度中：依据 6 项实测。")
    }

    func testWhyTendencyTracesReasonsVerbatim() {
        let result = PulseInterpretation.followUp(.whyTendency, inputs: fullInputs)
        let joined = result.paragraphs.joined(separator: "\n")
        XCTAssertTrue(joined.contains("气虚质倾向（62 分）"))
        XCTAssertTrue(joined.contains("· 脉率 76 次/分"))
        XCTAssertTrue(joined.contains("· 波形振幅偏弱"))
        XCTAssertTrue(result.factLines.contains("倾向依据：波形振幅偏弱"))
        XCTAssertTrue(result.missingItems.isEmpty)
    }

    func testWhyTendencyMissingIsNamed() {
        let result = PulseInterpretation.followUp(.whyTendency, inputs: .init())
        XCTAssertEqual(result.missingItems, ["体质倾向"])
        XCTAssertTrue(result.factLines.isEmpty)
    }

    func testChangeFirstRecordSaysSo() {
        let result = PulseInterpretation.followUp(.changeSinceLast, inputs: fullInputs)
        XCTAssertTrue(result.paragraphs.joined().contains("第一次记录"))
        XCTAssertEqual(result.missingItems, ["上次把脉记录"])
        XCTAssertTrue(result.factLines.contains("本次光学脉率 76 次/分"))
    }

    func testChangeComputesRateDifferenceAndTendencyChange() {
        let result = PulseInterpretation.followUp(
            .changeSinceLast, inputs: fullInputs,
            previous: .init(rate: 72, tendencyPrimary: "平和质",
                            dateText: "12月13日"))
        let joined = result.paragraphs.joined(separator: "\n")
        XCTAssertTrue(joined.contains("本次 76 次/分"))
        XCTAssertTrue(joined.contains("72 次/分，快了 4 次/分"))
        XCTAssertTrue(joined.contains("上次（12月13日）是平和质倾向"))
        XCTAssertTrue(result.factLines.contains("脉率差值 4 次/分"))
        XCTAssertTrue(result.missingItems.isEmpty)
    }

    func testChangeSameTendencyAndSlower() {
        var inputs = fullInputs
        inputs.rate = 70
        let result = PulseInterpretation.followUp(
            .changeSinceLast, inputs: inputs,
            previous: .init(rate: 74, tendencyPrimary: "气虚质"))
        let joined = result.paragraphs.joined(separator: "\n")
        XCTAssertTrue(joined.contains("慢了 4 次/分"))
        XCTAssertTrue(joined.contains("两次都是气虚质倾向，没有变"))
    }

    func testWhatToWatchUsesCareAndRedFlags() {
        let result = PulseInterpretation.followUp(
            .whatToWatch, inputs: fullInputs,
            carePriorities: ["作息：固定入睡时间"],
            redFlags: ["胸痛或呼吸困难立即打 120"])
        let joined = result.paragraphs.joined(separator: "\n")
        XCTAssertTrue(joined.contains("· 作息：固定入睡时间"))
        XCTAssertTrue(joined.contains("120"))
        XCTAssertTrue(result.factLines.contains("就医提醒：胸痛或呼吸困难立即打 120"))
        XCTAssertTrue(result.missingItems.isEmpty)
    }

    func testWhatToWatchMissingNamed() {
        let result = PulseInterpretation.followUp(.whatToWatch, inputs: .init())
        XCTAssertEqual(result.missingItems, ["保养优先项", "就医提醒"])
    }
}
