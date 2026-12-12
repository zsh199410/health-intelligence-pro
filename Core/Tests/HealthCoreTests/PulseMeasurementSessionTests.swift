import XCTest
@testable import HealthCore

final class PulseMeasurementSessionTests: XCTestCase {
    private let t = Date(timeIntervalSince1970: 1000)
    private func at(_ offset: Double) -> Date { t.addingTimeInterval(offset) }
    private func sample(_ start: Double, _ end: Double, source: PulseMeasurementSession.Source = .appleWatch,
                        value: Double = 76) -> PulseMeasurementSession.Sample {
        .init(value: value, start: at(start), end: at(end), source: source, sourceLabel: "test")
    }
    private func optical(_ rate: Double = 76) -> PulseMeasurementSession.Optical {
        .init(rate: rate, start: at(40), end: at(52), peakCount: 13,
              coefficientOfVariation: 0.08, channel: "green", coverage: 0.95)
    }
    private func baselineComplete() -> PulseMeasurementSession {
        var s = PulseMeasurementSession(createdAt: t)
        XCTAssertTrue(s.beginBaseline(at: at(30)))
        for m in PulseMeasurementSession.Metric.allCases {
            XCTAssertTrue(s.receiveBaseline(sample(31, 35), for: m, now: at(39)))
        }
        XCTAssertTrue(s.beginOptical(at: at(40)))
        return s
    }
    func testStrictFreshnessAndSourceAndDelayedSync() {
        var s = PulseMeasurementSession(createdAt: t)
        XCTAssertTrue(s.beginBaseline(at: at(30)))
        XCTAssertFalse(s.receiveBaseline(sample(29, 32), for: .heartRate, now: at(35)))
        XCTAssertFalse(s.receiveBaseline(sample(31, 32, source: .other), for: .heartRate, now: at(35)))
        XCTAssertFalse(s.receiveBaseline(sample(31, 60), for: .heartRate, now: at(35)))
        XCTAssertFalse(s.receiveBaseline(sample(31, 32, value: .nan), for: .heartRate, now: at(35)))
        XCTAssertTrue(s.receiveBaseline(sample(31, 32), for: .heartRate, now: at(70)))
        XCTAssertFalse(s.receiveBaseline(sample(29, 30), for: .heartRate, now: at(71)))
        XCTAssertEqual(s.baseline[.heartRate]?.status, .synchronized)
        XCTAssertFalse(s.beginOptical(at: at(72)))
    }
    func testTimeoutRequiresExplicitRetryOrSkip() {
        var s = PulseMeasurementSession(createdAt: t)
        XCTAssertTrue(s.beginBaseline(at: at(30)))
        for m in PulseMeasurementSession.Metric.allCases { s.timeoutBaseline(m) }
        XCTAssertFalse(s.beginOptical(at: at(40)))
        XCTAssertFalse(s.receiveBaseline(sample(31, 35), for: .heartRate, now: at(40)))
        s.retryBaseline(.heartRate)
        XCTAssertTrue(s.receiveBaseline(sample(31, 35), for: .heartRate, now: at(41)))
        for m in PulseMeasurementSession.Metric.allCases where m != .heartRate { s.skipBaseline(m) }
        XCTAssertTrue(s.beginOptical(at: at(42)))
    }
    func testRejectedCaptureCannotAdvanceOrLeakRate() {
        var s = baselineComplete()
        XCTAssertFalse(s.receiveOptical(optical(), qualityPassed: false, now: at(52)))
        XCTAssertNil(s.optical)
        XCTAssertEqual(s.opticalStatus, .rejected)
        XCTAssertFalse(s.beginECG(at: at(53)))
        XCTAssertTrue(s.retryOptical(at: at(54)))
        XCTAssertFalse(s.receiveOptical(optical(), qualityPassed: true, now: at(55)))
        XCTAssertNil(s.optical)
    }
    func testMissingECGNeverBecomesCompleteOrProducesDifference() {
        var s = baselineComplete()
        XCTAssertTrue(s.receiveOptical(optical(), qualityPassed: true, now: at(52)))
        XCTAssertTrue(s.beginECG(at: at(53)))
        XCTAssertFalse(s.receiveECG(sample(51, 52), now: at(55)))
        s.timeoutECG()
        XCTAssertFalse(s.finish(at: at(60)))
        s.skipECG()
        XCTAssertTrue(s.finish(at: at(61)))
        XCTAssertFalse(s.hasCompleteComparison)
        XCTAssertNil(s.opticalECGDifference)
    }
    func testCompleteComparisonKeepsOriginalRatesAndRoundTrips() throws {
        var s = baselineComplete()
        XCTAssertTrue(s.receiveOptical(optical(), qualityPassed: true, now: at(52)))
        XCTAssertTrue(s.beginECG(at: at(53)))
        XCTAssertTrue(s.receiveECG(sample(54, 84, value: 82), now: at(90)))
        XCTAssertTrue(s.finish(at: at(91)))
        XCTAssertTrue(s.hasCompleteComparison)
        XCTAssertEqual(s.opticalECGDifference, 6)
        XCTAssertEqual(s.optical?.rate, 76)
        XCTAssertEqual(s.ecg.sample?.value, 82)
        XCTAssertEqual(try JSONDecoder().decode(PulseMeasurementSession.self, from: JSONEncoder().encode(s)), s)
    }
    func testCancelPreventsFurtherTransitions() {
        var s = baselineComplete()
        s.cancel()
        XCTAssertFalse(s.receiveOptical(optical(), qualityPassed: true, now: at(52)))
        XCTAssertFalse(s.beginECG(at: at(53)))
        XCTAssertEqual(s.phase, .cancelled)
    }
    func testMalformedReferenceIsNotPersisted() throws {
        var s = PulseMeasurementSession(createdAt: t)
        XCTAssertTrue(s.beginBaseline(at: at(30)))
        XCTAssertFalse(s.receiveBaseline(sample(31, 32, value: .nan), for: .heartRate, now: at(35)))
        XCTAssertNil(s.baseline[.heartRate]?.sample)
        XCTAssertEqual(s.baseline[.heartRate]?.status, .outsideSession)
        XCTAssertNoThrow(try JSONEncoder().encode(s))
    }
    func testBaselineStepRejectsSampleBeforeIndividualRequest() {
        var s = PulseMeasurementSession(createdAt: t)
        XCTAssertTrue(s.beginBaseline(at: at(30)))
        XCTAssertFalse(s.receiveBaseline(sample(31, 35), for: .hrvSDNN, now: at(60), requestedSince: at(45)))
        XCTAssertEqual(s.baseline[.hrvSDNN]?.status, .outsideSession)
        XCTAssertTrue(s.receiveBaseline(sample(46, 50), for: .hrvSDNN, now: at(60), requestedSince: at(45)))
    }
    func testNewOpticalAttemptCannotAcceptPriorCompletedCapture() {
        var s = baselineComplete()
        XCTAssertTrue(s.beginOpticalAttempt(at: at(53)))
        XCTAssertFalse(s.receiveOptical(optical(), qualityPassed: true, now: at(55)))
        XCTAssertNil(s.optical)
        XCTAssertEqual(s.opticalStatus, .rejected)
    }
}
