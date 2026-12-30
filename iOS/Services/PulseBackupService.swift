import Foundation
import HealthCore

/// Explicit local backup export/import for pulse archive, report snapshots,
/// constitution questionnaire records and the health journal. Import is
/// previewed first (inspection + checksum, no writes), validates before
/// merging, never overwrites an existing record, and rolls back every file
/// if any write fails mid-import.
@MainActor enum PulseBackupService {
    enum BackupError: Error { case invalidBackup }

    struct ExportResult {
        let url: URL
        let inspection: PulseBackup.Inspection
        let byteCount: Int
        let checksum: String
    }

    struct ImportPreview {
        let inspection: PulseBackup.Inspection
        let byteCount: Int
        let checksum: String
    }

    static func exportFile() throws -> URL { try exportWithInspection().url }

    static func exportWithInspection() throws -> ExportResult {
        let backup = PulseBackup(
            exportedAt: Date(),
            archive: try PulseLocalArchive.load(),
            snapshots: try PulseAssessmentSnapshotStore.load().records,
            constitutionRecords: try PulseConstitutionScoreStore.read(),
            journalEntries: try JournalStore.loadEntries())
        guard backup.isValid else { throw BackupError.invalidBackup }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(backup)
        let stamp = ISO8601DateFormatter().string(from: backup.exportedAt)
            .replacingOccurrences(of: ":", with: "-")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("HealthIntelligence-Backup-\(stamp).json")
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return ExportResult(url: url, inspection: backup.inspection,
                            byteCount: data.count,
                            checksum: PulseBackup.checksum(of: data))
    }

    /// 只读预检：解码并校验，呈现内容构成与校验和，不写任何数据。
    static func inspectFile(_ url: URL) throws -> ImportPreview {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        let backup = try JSONDecoder().decode(PulseBackup.self, from: data)
        return ImportPreview(inspection: backup.inspection,
                             byteCount: data.count,
                             checksum: PulseBackup.checksum(of: data))
    }

    @discardableResult
    static func importFile(_ url: URL) throws -> PulseBackup.MergeCounts {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let backup = try JSONDecoder().decode(PulseBackup.self, from: Data(contentsOf: url))
        guard backup.isValid else { throw BackupError.invalidBackup }

        let currentArchive = try PulseLocalArchive.load()
        let currentSnapshots = try PulseAssessmentSnapshotStore.load().records
        let currentRecords = try PulseConstitutionScoreStore.read()
        let currentJournal = try JournalStore.loadEntries()
        guard let merged = backup.merged(into: currentArchive,
                                         snapshots: currentSnapshots,
                                         constitutionRecords: currentRecords)
        else { throw BackupError.invalidBackup }
        let journal = backup.mergedJournal(into: currentJournal)
        var counts = merged.counts
        counts.journalEntriesAdded = journal.added
        counts.skipped += journal.skipped

        // All validation passed in memory before any file is written.
        // Writes are all-or-nothing: any failure restores every original.
        do {
            try PulseLocalArchive.replace(with: merged.archive)
            try PulseAssessmentSnapshotStore.replace(with: merged.snapshots)
            try PulseConstitutionScoreStore.write(merged.constitutionRecords)
            try JournalStore.replaceEntries(journal.entries)
        } catch {
            try? PulseLocalArchive.replace(with: currentArchive)
            try? PulseAssessmentSnapshotStore.replace(with: currentSnapshots)
            try? PulseConstitutionScoreStore.write(currentRecords)
            try? JournalStore.replaceEntries(currentJournal)
            throw error
        }
        return counts
    }
}
