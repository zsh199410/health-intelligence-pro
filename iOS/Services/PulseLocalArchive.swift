import Foundation
import HealthCore

/// All call sites run on the UI thread. Never replace an unreadable archive with
/// an empty one. No cloud/NAS upload or HealthKit writes are performed here.
enum PulseLocalArchive {
    enum ArchiveError: Error { case unsupportedVersion, incompleteSession, invalidCapture, invalidArchive }
    private static func fileURL() throws -> URL {
        let folder = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        var directory = folder.appendingPathComponent("PulseArchive", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        return directory.appendingPathComponent("records-v1.json")
    }
    static func load() throws -> PulseArchive {
        let url = try fileURL()
        do {
            let archive = try JSONDecoder().decode(PulseArchive.self, from: Data(contentsOf: url))
            guard archive.schemaVersion == 1 else { throw ArchiveError.unsupportedVersion }
            guard archive.isValid else { throw ArchiveError.invalidArchive }
            return archive
        } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError {
            return PulseArchive()
        }
    }
    /// The original remains in place. Export is explicit and local.
    static func recoverySource() throws -> Data { try Data(contentsOf: fileURL()) }
    static func recoveryExport(_ data: Data, candidate: Bool) throws -> URL {
        let kind = candidate ? "candidate" : "original"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("PulseArchive-\(kind)-\(UUID().uuidString).json")
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
    private static func edit(_ change: (inout PulseArchive) throws -> Void) throws {
        var archive = try load()
        try change(&archive)
        guard archive.isValid else { throw ArchiveError.invalidArchive }
        let data = try JSONEncoder().encode(archive)
        try data.write(to: fileURL(), options: [.atomic, .completeFileProtection])
    }
    static func capture(_ optical: PulseMeasurementSession.Optical, waveform: PulseArchive.WaveformSummary?, trace: PulseArchive.Trace? = nil, signalFeatures: PulseSignalFeatures? = nil) throws {
        try edit { guard $0.upsertCapture(optical, waveform: waveform, trace: trace, signalFeatures: signalFeatures) else { throw ArchiveError.invalidCapture } }
    }
    static func capturePrecisionRound(_ optical: PulseMeasurementSession.Optical,
                                      prior: PulsePrecisionSeries,
                                      waveform: PulseArchive.WaveformSummary?,
                                      trace: PulseArchive.Trace?,
                                      signalFeatures: PulseSignalFeatures?) throws -> PulsePrecisionSeries {
        var committed: PulsePrecisionSeries?
        try edit {
            guard let next = $0.recordPrecisionRound(optical, prior: prior, waveform: waveform,
                trace: trace, signalFeatures: signalFeatures) else { throw ArchiveError.invalidCapture }
            committed = next
        }
        guard let committed else { throw ArchiveError.invalidCapture }
        return committed
    }
    /// First watch rate wins (see PulseArchive.attachWatchRate); a
    /// no-op attach must not rewrite the archive file.
    static func attachWatchRate(_ optical: PulseMeasurementSession.Optical, watchRate: Double) throws {
        var archive = try load()
        guard archive.attachWatchRate(optical, watchRate: watchRate) else { return }
        guard archive.isValid else { throw ArchiveError.invalidArchive }
        let data = try JSONEncoder().encode(archive)
        try data.write(to: fileURL(), options: [.atomic, .completeFileProtection])
    }
    static func session(_ session: PulseMeasurementSession, ecgClassification: String?) throws {
        try edit { guard $0.attachSession(session, ecgClassification: ecgClassification) else { throw ArchiveError.incompleteSession } }
    }
    static func precision(_ series: PulsePrecisionSeries) throws {
        try edit { guard $0.upsertPrecisionSeries(series) else { throw ArchiveError.incompleteSession } }
    }
    static func deletePrecision(_ id: UUID) throws { try edit { $0.removePrecisionSeries(id) } }
    static func delete(_ id: UUID) throws { try edit { $0.remove(id) } }
    /// Backup import only: caller merged and validated in memory first.
    static func replace(with archive: PulseArchive) throws {
        guard archive.schemaVersion == 1, archive.isValid else { throw ArchiveError.invalidArchive }
        _ = try load()
        let data = try JSONEncoder().encode(archive)
        try data.write(to: fileURL(), options: [.atomic, .completeFileProtection])
    }
}
