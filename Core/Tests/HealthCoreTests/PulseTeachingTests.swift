import XCTest
@testable import HealthCore
final class PulseTeachingTests: XCTestCase {
    func testEveryPulseHasDistinctTeachingAndBoundaries() {
        let names = PulseKnowledge.entries.map(\.name) + ["大"]
        let profiles = names.map(PulseTeaching.profile)
        XCTAssertEqual(Set(profiles.map(\.distinction)).count, 29)
        for (name, p) in zip(names, profiles) {
            XCTAssertFalse(p.comparison.isEmpty)
            XCTAssertFalse(p.source.isEmpty)
            XCTAssertEqual(p.layers.count, 3)
            XCTAssertTrue(p.layers.allSatisfy { (0...1).contains($0) })
            XCTAssertTrue(PulseTeaching.sensorBoundary(name).contains("不能") || PulseTeaching.sensorBoundary(name).contains("不据此"))
        }
        XCTAssertGreaterThan(PulseTeaching.profile("浮").layers[0], PulseTeaching.profile("浮").layers[2])
        XCTAssertLessThan(PulseTeaching.profile("沉").layers[0], PulseTeaching.profile("沉").layers[2])
        XCTAssertNotEqual(PulseTeaching.profile("大").pace, PulseTeaching.profile("疾").pace)
    }
}
