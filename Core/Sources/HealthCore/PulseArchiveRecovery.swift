import Foundation

/// Read-only salvage of complete, independently valid v1 records. Never
/// rewrites an input file or fabricates a missing field or precision round.
public enum PulseArchiveRecovery {
    public struct Preview: Equatable, Sendable {
        public let totalEntries: Int
        public let recoveredEntries: Int
        public let totalGroups: Int
        public let recoveredGroups: Int
        public let candidate: PulseArchive
    }
    public enum RecoveryError: Error { case unsupportedOrMalformed, noRecoverableEntries, invalidCandidate }
    public static func preview(_ data: Data) throws -> Preview {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              root["schemaVersion"] as? Int == 1,
              let rows = root["entries"] as? [Any] else { throw RecoveryError.unsupportedOrMalformed }
        let groups: [Any]
        if let raw = root["precisionSeries"], !(raw is NSNull) {
            guard let values = raw as? [Any] else { throw RecoveryError.unsupportedOrMalformed }
            groups = values
        } else { groups = [] }
        func decode<T: Decodable>(_ type: T.Type, _ object: Any) -> T? {
            guard JSONSerialization.isValidJSONObject(object),
                  let bytes = try? JSONSerialization.data(withJSONObject: object) else { return nil }
            return try? JSONDecoder().decode(type, from: bytes)
        }
        func archive(_ entries: [Any], _ groups: [Any]) -> PulseArchive? {
            decode(PulseArchive.self, ["schemaVersion": 1, "entries": entries, "precisionSeries": groups])
        }
        // Count IDs even for rows whose other fields are damaged.
        let rawIDs = rows.compactMap { row -> UUID? in
            guard let object = row as? [String: Any], let id = object["id"] as? String else { return nil }
            return UUID(uuidString: id)
        }
        let idCounts = Dictionary(grouping: rawIDs, by: { $0 })
        let decoded = rows.compactMap { row -> (raw: Any, entry: PulseArchive.Entry)? in
            guard let e = decode(PulseArchive.Entry.self, row) else { return nil }
            return (row, e)
        }
        let candidates = decoded.filter { pair in
            idCounts[pair.entry.id]?.count == 1 &&
            decoded.filter { $0.entry.optical == pair.entry.optical }.count == 1 &&
            archive([pair.raw], [])?.isValid == true
        }
        guard !candidates.isEmpty else { throw RecoveryError.noRecoverableEntries }
        let recovered = candidates.map { $0.raw }
        let groupIDs = groups.compactMap { row -> UUID? in
            guard let object = row as? [String: Any], let id = object["id"] as? String else { return nil }
            return UUID(uuidString: id)
        }
        let groupCounts = Dictionary(grouping: groupIDs, by: { $0 })
        let keptGroups = groups.filter { raw in
            guard let group = decode(PulsePrecisionSeries.self, raw),
                  groupCounts[group.id]?.count == 1 else { return false }
            return archive(recovered, [raw])?.isValid == true
        }
        guard let candidate = archive(recovered, keptGroups), candidate.isValid else { throw RecoveryError.invalidCandidate }
        return Preview(totalEntries: rows.count, recoveredEntries: candidate.entries.count,
                       totalGroups: groups.count, recoveredGroups: candidate.completedPrecisionSeries.count, candidate: candidate)
    }
}
