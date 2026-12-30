import Foundation

/// Preserve individual measurements; deduplicate only identical HealthKit IDs.
public enum PulseHealthTrend {
    public struct Point: Identifiable, Equatable, Sendable {
        public let id: UUID
        public let start: Date
        public let end: Date
        public let value: Double
        public let source: String
        public init(id: UUID, start: Date, end: Date, value: Double, source: String) {
            self.id = id; self.start = start; self.end = end; self.value = value; self.source = source
        }
    }
    public static func validated(_ points: [Point], from cutoff: Date, through now: Date) -> [Point] {
        guard cutoff <= now else { return [] }
        var seen = Set<UUID>()
        return points.filter {
            $0.value.isFinite && $0.start.timeIntervalSince1970.isFinite &&
            $0.end.timeIntervalSince1970.isFinite && $0.start >= cutoff &&
            $0.start <= $0.end && $0.end <= now && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            seen.insert($0.id).inserted
        }.sorted { $0.end == $1.end ? $0.id.uuidString < $1.id.uuidString : $0.end < $1.end }
    }
}
