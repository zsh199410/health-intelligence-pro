import XCTest
@testable import HealthCore

final class PulseCaptureGuidanceTests: XCTestCase {

    func testTierNotPlacedAndPartial() {
        XCTAssertEqual(PulsePlacementGuidance.tier(for: PulsePlacementSignals()), .notPlaced)
        XCTAssertEqual(
            PulsePlacementGuidance.tier(for: PulsePlacementSignals(contactRatio: 0.3)),
            .partialCover)
        // 接触比恰好 0.5 不再算部分覆盖（与服务 0.5 口径一致）
        XCTAssertEqual(
            PulsePlacementGuidance.tier(for: PulsePlacementSignals(
                contactRatio: 0.5, meanRed: 0.5)),
            .ready)
    }

    func testTierLeakingBeatsDarkAndDirection() {
        let leak = PulsePlacementSignals(
            contactRatio: 0.9, meanRed: 0.2, ambientLeakSuspected: true)
        XCTAssertEqual(PulsePlacementGuidance.tier(for: leak), .leaking)
        let sided = PulsePlacementSignals(
            contactRatio: 0.9, meanRed: 0.5, contrastX: 0.08, contrastY: -0.06)
        XCTAssertEqual(PulsePlacementGuidance.tier(for: sided), .leaking)
        XCTAssertEqual(PulsePlacementGuidance.leakDirectionText(for: sided),
                       "向左移一点，向下移一点，盖严漏光的一侧。")
        XCTAssertTrue(PulsePlacementGuidance.liveText(for: sided).contains("有漏光"))
        XCTAssertNil(PulsePlacementGuidance.leakDirectionText(
            for: PulsePlacementSignals(contrastX: 0.04, contrastY: -0.04)))
    }

    func testTierDarkOverexposedReady() {
        XCTAssertEqual(
            PulsePlacementGuidance.tier(for: PulsePlacementSignals(
                contactRatio: 0.9, meanRed: 0.2)),
            .tooDark)
        XCTAssertEqual(
            PulsePlacementGuidance.tier(for: PulsePlacementSignals(
                contactRatio: 0.9, meanRed: 0.9)),
            .overexposed)
        XCTAssertEqual(
            PulsePlacementGuidance.tier(for: PulsePlacementSignals(
                contactRatio: 0.9, meanRed: 0.5, meanClippedFraction: 0.2)),
            .overexposed)
        // 稳定覆盖优先于其他信号
        XCTAssertEqual(
            PulsePlacementGuidance.tier(for: PulsePlacementSignals(
                contactRatio: 0.2, ambientLeakSuspected: true, stableCovered: true)),
            .ready)
        XCTAssertTrue(PulsePlacementTier.ready.instruction.contains("保持静止"))
        XCTAssertTrue(PulsePlacementTier.tooDark.nextStepText.contains("放松压力"))
    }

    func testChecklistByCode() {
        let cover = PulseTroubleshooting.checklist(forRejectCode: "C-COVERAGE")
        XCTAssertEqual(cover.category, .placement)
        XCTAssertEqual(cover.items.count, 4)
        XCTAssertTrue(cover.summaryText.contains("位置覆盖"))
        XCTAssertEqual(PulseTroubleshooting.checklist(forRejectCode: "E-CHANNEL-CONFLICT").category, .light)
        XCTAssertEqual(PulseTroubleshooting.checklist(forRejectCode: "Q-FLAT").category, .placement)
        XCTAssertEqual(PulseTroubleshooting.checklist(forRejectCode: "E-PEAKS").category, .stability)
        XCTAssertEqual(PulseTroubleshooting.checklist(forRejectCode: "P-DURATION").category, .duration)
        XCTAssertEqual(PulseTroubleshooting.checklist(forRejectCode: "S-LIGHT-LIMIT").category, .light)
        XCTAssertEqual(PulseTroubleshooting.checklist(forRejectCode: "S-NO-FRAMES").category, .device)
        // 信号偏弱不等于脉弱，文案必须明示
        let flat = PulseTroubleshooting.checklist(forRejectCode: "E-SWING")
        XCTAssertTrue(flat.items.contains { $0.detail.contains("不等于脉弱") })
    }

    func testChecklistUnknownIsHonest() {
        for code in [nil, "X-UNKNOWN", ""] as [String?] {
            let list = PulseTroubleshooting.checklist(forRejectCode: code)
            XCTAssertEqual(list.category, .unknown)
            XCTAssertTrue(list.headline.contains("原因未明"))
            XCTAssertTrue(list.retryAdvice.contains("不等于身体异常"))
            XCTAssertFalse(list.items.isEmpty)
        }
    }

    func testEscalationAfterThreeSameCategory() {
        XCTAssertNil(PulseTroubleshooting.escalationText(recentRejectCodes: []))
        XCTAssertNil(PulseTroubleshooting.escalationText(
            recentRejectCodes: ["Q-CLIP", "Q-CONTACT"]))
        // 三次不同类不升级
        XCTAssertNil(PulseTroubleshooting.escalationText(
            recentRejectCodes: ["Q-CLIP", "E-PEAKS", "S-NO-FRAMES"]))
        let text = PulseTroubleshooting.escalationText(
            recentRejectCodes: ["Q-CLIP", "C-COVERAGE", "Q-CONTACT", "E-PEAKS"])
        XCTAssertNotNil(text)
        XCTAssertTrue(text!.contains("3 次同类失败（位置覆盖）"))
        XCTAssertTrue(text!.contains("不要原样反复重测"))
    }
}
