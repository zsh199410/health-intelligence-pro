import XCTest
@testable import HealthCore

final class RecordSearchBackupTests: XCTestCase {
    func testMetricAliasesAndNormalization() {
        XCTAssertTrue(RecordSearch.metricMatches(
            query: "血氧饱和度", id: "oxygenSaturation", name: "血氧",
            unitText: "%", groupName: "呼吸与睡眠相关"))
        XCTAssertTrue(RecordSearch.metricMatches(
            query: " SpO2 ", id: "oxygenSaturation", name: "血氧",
            unitText: "%", groupName: "呼吸与睡眠相关"))
        XCTAssertTrue(RecordSearch.metricMatches(
            query: "血压", id: "systolic", name: "收缩压",
            unitText: "mmHg", groupName: "心脏与循环"))
        XCTAssertTrue(RecordSearch.metricMatches(
            query: "", id: "hrv", name: "心率变异性（HRV）",
            unitText: "毫秒", groupName: "心脏与循环"))
        XCTAssertFalse(RecordSearch.metricMatches(
            query: "血糖", id: "oxygenSaturation", name: "血氧",
            unitText: "%", groupName: "呼吸与睡眠相关"))
    }

    func testJournalSearch() {
        XCTAssertTrue(RecordSearch.journalMatches(
            query: "头晕", title: "晨起不适", detail: "轻微头晕，休息后缓解",
            categoryName: "症状"))
        XCTAssertFalse(RecordSearch.journalMatches(
            query: "用药", title: "晨起不适", detail: "轻微头晕",
            categoryName: "症状"))
    }

    func testFreshnessClassification() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertEqual(RecordFreshness.classify(recordedAt: nil, now: now), .missing)
        XCTAssertEqual(RecordFreshness.classify(
            recordedAt: now.addingTimeInterval(-3600), now: now), .recent)
        XCTAssertEqual(RecordFreshness.classify(
            recordedAt: now.addingTimeInterval(-8 * 24 * 3600), now: now), .stale)
        // 未来时间戳不误报陈旧。
        XCTAssertEqual(RecordFreshness.classify(
            recordedAt: now.addingTimeInterval(3600), now: now), .recent)
    }

    func testBackupJournalRoundTripInspectionAndMerge() throws {
        let t = Date(timeIntervalSince1970: 5000)
        let existing = JournalEntry(timestamp: t, category: .note, title: "已有", detail: "")
        let incoming = JournalEntry(timestamp: t.addingTimeInterval(60),
                                    category: .medication, title: "服药记录", detail: "晨")
        let backup = PulseBackup(exportedAt: t, archive: PulseArchive(),
                                 snapshots: [], constitutionRecords: [],
                                 journalEntries: [existing, incoming])
        XCTAssertTrue(backup.isValid)
        XCTAssertEqual(backup.inspection.journalEntryCount, 2)
        XCTAssertEqual(backup.inspection.earliestRecordAt, t)
        XCTAssertEqual(backup.inspection.latestRecordAt, t.addingTimeInterval(60))

        let decoded = try JSONDecoder().decode(
            PulseBackup.self, from: JSONEncoder().encode(backup))
        XCTAssertEqual(decoded, backup)

        let merged = decoded.mergedJournal(into: [existing])
        XCTAssertEqual(merged.added, 1)
        XCTAssertEqual(merged.skipped, 1)
        XCTAssertEqual(merged.entries.map(\.id), [incoming.id, existing.id])
    }

    func testLegacyBackupWithoutJournalStillValid() throws {
        let t = Date(timeIntervalSince1970: 6000)
        let backup = PulseBackup(exportedAt: t, archive: PulseArchive(),
                                 snapshots: [], constitutionRecords: [],
                                 journalEntries: [JournalEntry(
                                    timestamp: t, category: .symptom,
                                    title: "症状", detail: "")])
        var json = try XCTUnwrap(JSONSerialization.jsonObject(
            with: JSONEncoder().encode(backup)) as? [String: Any])
        json.removeValue(forKey: "journalEntries")
        let legacy = try JSONDecoder().decode(
            PulseBackup.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(legacy.journalEntries)
        XCTAssertNil(legacy.inspection.journalEntryCount)
        XCTAssertTrue(legacy.isValid)
        XCTAssertEqual(legacy.mergedJournal(into: []).added, 0)
    }

    func testValidationIssuesAreItemized() {
        let t = Date(timeIntervalSince1970: 7000)
        let dup = JournalEntry(timestamp: t, category: .note, title: "同", detail: "")
        let backup = PulseBackup(exportedAt: t, archive: PulseArchive(),
                                 snapshots: [], constitutionRecords: [],
                                 journalEntries: [dup, dup])
        XCTAssertFalse(backup.isValid)
        XCTAssertEqual(backup.validationIssues, ["健康日志存在重复 ID"])
    }

    func testChecksumStableAndSensitive() {
        let a = PulseBackup.checksum(of: Data("backup".utf8))
        XCTAssertEqual(a, PulseBackup.checksum(of: Data("backup".utf8)))
        XCTAssertNotEqual(a, PulseBackup.checksum(of: Data("backuq".utf8)))
        XCTAssertEqual(a.count, 16)
    }
}
