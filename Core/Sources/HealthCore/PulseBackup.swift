import Foundation

/// One-file local backup of pulse archive, saved report snapshots and
/// constitution questionnaire records. Export/import is explicit and local;
/// import never overwrites an existing record with the same identity.
public struct PulseBackup: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public let version: Int
    public let exportedAt: Date
    public let archive: PulseArchive
    public let snapshots: [PulseAssessmentSnapshot]
    public let constitutionRecords: [ConstitutionStandardScore.Record]
    /// 健康日志（症状/用药/笔记）。旧版备份无此字段，解码为 nil 仍有效；
    /// 此前日志不在任何备份内，卸载即丢失。
    public let journalEntries: [JournalEntry]?

    public init(exportedAt: Date, archive: PulseArchive,
                snapshots: [PulseAssessmentSnapshot],
                constitutionRecords: [ConstitutionStandardScore.Record],
                journalEntries: [JournalEntry] = []) {
        version = Self.currentVersion
        self.exportedAt = exportedAt
        self.archive = archive
        self.snapshots = snapshots
        self.constitutionRecords = constitutionRecords
        self.journalEntries = journalEntries
    }

    /// 逐项校验问题（空数组 = 通过）。导入预检直接呈现，
    /// 不再只给一句「未通过校验」。
    public var validationIssues: [String] {
        var issues: [String] = []
        if version != Self.currentVersion {
            issues.append("备份版本 \(version) 与当前版本 \(Self.currentVersion) 不一致")
        }
        if !exportedAt.timeIntervalSince1970.isFinite {
            issues.append("导出时间无效")
        }
        if !archive.isValid { issues.append("把脉档案校验未通过") }
        if Set(snapshots.map(\.id)).count != snapshots.count {
            issues.append("报告快照存在重复 ID")
        }
        if !snapshots.allSatisfy(\.isValid) {
            issues.append("存在校验未通过的报告快照")
        }
        if Set(constitutionRecords.map(\.id)).count != constitutionRecords.count {
            issues.append("体质问卷记录存在重复 ID")
        }
        if let journalEntries {
            if Set(journalEntries.map(\.id)).count != journalEntries.count {
                issues.append("健康日志存在重复 ID")
            }
            if journalEntries.contains(where: {
                !$0.timestamp.timeIntervalSince1970.isFinite
                    || $0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }) {
                issues.append("存在时间无效或标题为空的健康日志")
            }
        }
        return issues
    }

    public var isValid: Bool { validationIssues.isEmpty }

    /// 导入前预检摘要：只读呈现，不写任何数据。
    public struct Inspection: Equatable, Sendable {
        public let version: Int
        public let exportedAt: Date
        public let archiveEntryCount: Int
        public let snapshotCount: Int
        public let constitutionRecordCount: Int
        /// nil = 旧版备份未包含健康日志（不是 0 条）。
        public let journalEntryCount: Int?
        public let earliestRecordAt: Date?
        public let latestRecordAt: Date?
        public let issues: [String]
        public var isValid: Bool { issues.isEmpty }
    }

    public var inspection: Inspection {
        var dates: [Date] = archive.entries.map { $0.optical.end }
        dates += snapshots.map(\.measuredAt)
        dates += constitutionRecords.map(\.date)
        dates += (journalEntries ?? []).map(\.timestamp)
        let finite = dates.filter { $0.timeIntervalSince1970.isFinite }
        return Inspection(
            version: version, exportedAt: exportedAt,
            archiveEntryCount: archive.entries.count,
            snapshotCount: snapshots.count,
            constitutionRecordCount: constitutionRecords.count,
            journalEntryCount: journalEntries?.count,
            earliestRecordAt: finite.min(), latestRecordAt: finite.max(),
            issues: validationIssues)
    }

    /// 文件内容校验和（FNV-1a 64 位，十六进制）。只用于核对文件
    /// 是否为导出时那一份、传输有无损坏，不作安全签名。
    public static func checksum(of data: Data) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in data {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(format: "%016llx", hash)
    }

    /// 健康日志合并：同 ID 跳过不覆盖，返回按时间倒序的完整列表。
    public func mergedJournal(into existing: [JournalEntry])
        -> (entries: [JournalEntry], added: Int, skipped: Int) {
        let incoming = journalEntries ?? []
        var seen = Set(existing.map(\.id))
        var merged = existing
        var added = 0, skipped = 0
        for entry in incoming {
            if seen.contains(entry.id) { skipped += 1 }
            else { seen.insert(entry.id); merged.append(entry); added += 1 }
        }
        merged.sort { $0.timestamp > $1.timestamp }
        return (merged, added, skipped)
    }

    public struct MergeCounts: Equatable, Sendable {
        public var entriesAdded = 0
        public var snapshotsAdded = 0
        public var constitutionRecordsAdded = 0
        public var journalEntriesAdded = 0
        public var skipped = 0
        public init() {}
    }

    /// Pure merge used by the app layer and tests. Existing identities win;
    /// conflicting or duplicate records are skipped, never overwritten.
    public func merged(into archive: PulseArchive,
                       snapshots: [PulseAssessmentSnapshot],
                       constitutionRecords: [ConstitutionStandardScore.Record])
        -> (archive: PulseArchive, snapshots: [PulseAssessmentSnapshot],
            constitutionRecords: [ConstitutionStandardScore.Record], counts: MergeCounts)? {
        guard isValid, archive.isValid else { return nil }
        var counts = MergeCounts()
        var nextArchive = archive
        let addedEntries = nextArchive.mergeEntries(self.archive.entries)
        counts.entriesAdded = addedEntries
        counts.skipped += self.archive.entries.count - addedEntries

        var snapshotArchive = PulseAssessmentSnapshotArchive(records: snapshots)
        guard snapshotArchive.isValid else { return nil }
        for record in self.snapshots {
            if snapshotArchive.records.contains(where: { $0.id == record.id }) {
                counts.skipped += 1
            } else if snapshotArchive.save(record) {
                counts.snapshotsAdded += 1
            } else {
                counts.skipped += 1
            }
        }

        var records = constitutionRecords
        for record in self.constitutionRecords {
            if records.contains(where: { $0.id == record.id }) {
                counts.skipped += 1
            } else {
                records.append(record)
                counts.constitutionRecordsAdded += 1
            }
        }
        guard nextArchive.isValid else { return nil }
        return (nextArchive, snapshotArchive.records, records, counts)
    }
}
