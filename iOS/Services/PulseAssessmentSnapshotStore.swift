import Foundation
import HealthCore

@MainActor enum PulseAssessmentSnapshotStore {
    enum StoreError: Error { case invalidArchive, invalidSnapshot }
    private static func url() throws -> URL {
        var folder = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("PulseAssessmentSnapshots", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        return folder.appendingPathComponent("snapshots-v1.json")
    }
    static func load() throws -> PulseAssessmentSnapshotArchive {
        do {
            let result = try JSONDecoder().decode(PulseAssessmentSnapshotArchive.self, from: Data(contentsOf: url()))
            guard result.isValid else { throw StoreError.invalidArchive }
            return result
        } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError { return .init() }
    }
    static func save(_ snapshot: PulseAssessmentSnapshot) throws {
        var archive = try load()
        guard archive.save(snapshot) else { throw StoreError.invalidSnapshot }
        try JSONEncoder().encode(archive).write(to: url(), options: [.atomic, .completeFileProtection])
    }
    /// Backup import only: caller merged and validated in memory first.
    static func replace(with records: [PulseAssessmentSnapshot]) throws {
        let archive = PulseAssessmentSnapshotArchive(records: records)
        guard archive.isValid else { throw StoreError.invalidArchive }
        _ = try load()
        try JSONEncoder().encode(archive).write(to: url(), options: [.atomic, .completeFileProtection])
    }
    static func delete(_ id: UUID) throws {
        var archive = try load(); archive.remove(id)
        try JSONEncoder().encode(archive).write(to: url(), options: [.atomic, .completeFileProtection])
    }
}
