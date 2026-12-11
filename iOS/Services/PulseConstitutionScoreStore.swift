import Foundation
import HealthCore

enum PulseConstitutionScoreStore {
    private static func fileURL() throws -> URL {
        var folder = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("ConstitutionStandardScore", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        return folder.appendingPathComponent("gbt46939-2025.json")
    }
    static func read() throws -> [ConstitutionStandardScore.Record] {
        do { return try JSONDecoder().decode([ConstitutionStandardScore.Record].self, from: Data(contentsOf: fileURL())) }
        catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError { return [] }
    }
    static func write(_ entries: [ConstitutionStandardScore.Record]) throws {
        try JSONEncoder().encode(entries).write(to: fileURL(), options: [.atomic, .completeFileProtection])
    }
}
