import Foundation
import HealthCore

/// Explicit local backup export/import for pulse archive, report snapshots
/// and constitution questionnaire records. Import validates first and never
/// overwrites an existing record; failures leave originals in place.
@MainActor enum PulseBackupService {
    enum BackupError: Error { case invalidBackup }

    static func exportFile() throws -> URL {
        let backup = PulseBackup(
            exportedAt: Date(),
            archive: try PulseLocalArchive.load(),
            snapshots: try PulseAssessmentSnapshotStore.load().records,
            constitutionRecords: try PulseConstitutionScoreStore.read())
        guard backup.isValid else { throw BackupError.invalidBackup }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(backup)
        let stamp = ISO8601DateFormatter().string(from: backup.exportedAt)
            .replacingOccurrences(of: ":", with: "-")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("HealthIntelligence-Backup-\(stamp).json")
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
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
        guard let merged = backup.merged(into: currentArchive,
                                         snapshots: currentSnapshots,
                                         constitutionRecords: currentRecords)
        else { throw BackupError.invalidBackup }

        // All validation passed in memory before any file is written.
        try PulseLocalArchive.replace(with: merged.archive)
        try PulseAssessmentSnapshotStore.replace(with: merged.snapshots)
        try PulseConstitutionScoreStore.write(merged.constitutionRecords)
        return merged.counts
    }
}
