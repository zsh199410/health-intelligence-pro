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

    public init(exportedAt: Date, archive: PulseArchive,
                snapshots: [PulseAssessmentSnapshot],
                constitutionRecords: [ConstitutionStandardScore.Record]) {
        version = Self.currentVersion
        self.exportedAt = exportedAt
        self.archive = archive
        self.snapshots = snapshots
        self.constitutionRecords = constitutionRecords
    }

    public var isValid: Bool {
        version == Self.currentVersion
            && exportedAt.timeIntervalSince1970.isFinite
            && archive.isValid
            && Set(snapshots.map(\.id)).count == snapshots.count
            && snapshots.allSatisfy(\.isValid)
            && Set(constitutionRecords.map(\.id)).count == constitutionRecords.count
    }

    public struct MergeCounts: Equatable, Sendable {
        public var entriesAdded = 0
        public var snapshotsAdded = 0
        public var constitutionRecordsAdded = 0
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
