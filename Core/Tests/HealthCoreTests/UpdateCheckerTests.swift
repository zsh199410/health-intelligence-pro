import Foundation
import XCTest
@testable import HealthCore

final class UpdateCheckerTests: XCTestCase {
    func testNASVersionDecodesAndComparesBuild() throws {
        let data = Data(#"{"build":56,"notes":"报告与档案","file":"HealthIntelligence-2.0.0-Build56-unsigned.ipa"}"#.utf8)
        let version = try XCTUnwrap(NASUpdateVersion.decode(data))
        XCTAssertEqual(version.build, 56)
        XCTAssertTrue(version.isNewer(thanInstalledBuild: 55))
        XCTAssertFalse(version.isNewer(thanInstalledBuild: 56))
        XCTAssertEqual(UpdateChecker.productionTrustedHosts, ["ppg.vip668.xin"])
    }

    func testNASVersionRejectsUnsafePayloads() {
        XCTAssertNil(NASUpdateVersion.decode(Data("not json".utf8)))
        XCTAssertNil(NASUpdateVersion.decode(Data(#"{"build":0,"notes":"x","file":"a.ipa"}"#.utf8)))
        XCTAssertNil(NASUpdateVersion.decode(Data(#"{"build":56,"notes":"x","file":"../a.ipa"}"#.utf8)))
        XCTAssertNil(NASUpdateVersion.decode(Data(#"{"build":56,"notes":"x","file":"a.zip"}"#.utf8)))
        XCTAssertNil(NASUpdateVersion.decode(Data(#"{"build":56,"notes":"","file":"a.ipa"}"#.utf8)))
    }

    func testSHA256KnownVector() {
        XCTAssertEqual(
            UpdateIntegrity.sha256Hex(of: Data()),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        XCTAssertTrue(UpdateIntegrity.verify(data: Data(), expectedSHA256:
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"))
        XCTAssertFalse(UpdateIntegrity.verify(data: Data([1]), expectedSHA256:
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"))
    }
}
