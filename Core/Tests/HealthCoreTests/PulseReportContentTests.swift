import XCTest
@testable import HealthCore

final class PulseReportContentTests: XCTestCase {
    func testIndependentReportDoesNotInventWatchResults() {
        let t = Date(timeIntervalSince1970: 100)
        let o = PulseMeasurementSession.Optical(rate: 76, start: t, end: t.addingTimeInterval(12), peakCount: 13, coefficientOfVariation: 0.08, channel: "green", coverage: 0.95)
        let report = PulseReportContent(entry: .init(optical: o, waveform: nil))
        XCTAssertTrue(report.text.contains("76.0"))
        XCTAssertTrue(report.text.contains("没有已完成的联合流程"))
        XCTAssertTrue(report.text.contains("未保存，不补造波形"))
        XCTAssertFalse(report.text.contains("ECG 平均心率："))
    }
}
