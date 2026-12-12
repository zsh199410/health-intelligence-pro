import Foundation

/// Descriptive rate references, not synchronized beat pairs or an accuracy test.
public enum PulseRateReferenceReview {
    public enum Kind: String, CaseIterable, Equatable, Sendable {
        case heartRate = "Watch 心率", ecg = "Watch ECG 平均心率"
    }
    public struct Reference: Equatable, Sendable {
        public let id: UUID
        public let kind: Kind
        public let rate: Double
        public let start: Date
        public let end: Date
        public let source: PulseEvidenceReview.Source
        public let sourceLabel: String
        public init(id: UUID, kind: Kind, rate: Double, start: Date, end: Date,
                    source: PulseEvidenceReview.Source, sourceLabel: String) {
            self.id = id; self.kind = kind; self.rate = rate; self.start = start
            self.end = end; self.source = source; self.sourceLabel = sourceLabel
        }
    }
    public enum Relation: String, Equatable, Sendable {
        case inside = "心率记录位于采集窗口内"
        case similarWindow = "ECG 与光学时间窗接近"
        case independent = "独立或仅部分重叠的时段"
    }
    public struct Match: Identifiable, Equatable, Sendable {
        public let roundIndex: Int
        public let optical: PulseMeasurementSession.Optical
        public let reference: Reference
        public let relation: Relation
        public let overlapSeconds: Double
        public let gapSeconds: Double
        public var id: String { "\(roundIndex)-\(reference.kind.rawValue)" }
        public var absoluteDifference: Double { abs(optical.rate - reference.rate) }
        public var textLines: [String] {
            func fmt(_ x: Double) -> String { String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), x) }
            let formatter = ISO8601DateFormatter()
            return [
                "第 \(roundIndex + 1) 轮 · \(reference.kind.rawValue)",
                "光学 \(fmt(optical.rate))；参考 \(fmt(reference.rate)) 次/分；数值绝对差 \(fmt(absoluteDifference)) 次/分",
                relation.rawValue + " · 交集 \(fmt(overlapSeconds)) 秒；窗口间隔 \(fmt(gapSeconds)) 秒",
                "光学：\(formatter.string(from: optical.start)) – \(formatter.string(from: optical.end))",
                "参考：\(formatter.string(from: reference.start)) – \(formatter.string(from: reference.end)) · \(reference.sourceLabel)",
                "参考记录 ID：\(reference.id.uuidString)",
                "数值对照不是逐搏同步、误差认证或疾病判断。"
            ]
        }
    }
    private struct Candidate {
        let match: Match
        let rank: Int
        let midpointDistance: Double
    }
    /// Match by time and known source only, never by closeness of pulse values.
    /// A reference is assigned to at most one actual round. Ten minutes is
    /// an explicit engineering display window, not a clinical pairing rule.
    public static func matches(_ assessment: PulseAssessment, references: [Reference]) -> [Match] {
        guard assessment.outcome == .accepted || assessment.outcome == .inconsistent else { return [] }
        let grouped = Dictionary(grouping: references, by: \.id)
        let unique = grouped.values.compactMap { group -> Reference? in
            guard let first = group.first, group.allSatisfy({ $0 == first }) else { return nil }
            return first
        }.filter {
            $0.source == .watch && !$0.sourceLabel.isEmpty && $0.rate.isFinite && $0.rate > 0 &&
            $0.start.timeIntervalSince1970.isFinite && $0.end.timeIntervalSince1970.isFinite &&
            $0.start <= $0.end && $0.end <= assessment.date
        }
        var candidates: [Candidate] = []
        for reference in unique {
            for (index, round) in assessment.rounds.enumerated() {
                let duration = round.end.timeIntervalSince(round.start)
                let referenceDuration = reference.end.timeIntervalSince(reference.start)
                let overlap = max(0, min(round.end, reference.end).timeIntervalSince(max(round.start, reference.start)))
                let gap = max(0, max(round.start, reference.start).timeIntervalSince(min(round.end, reference.end)))
                guard gap <= 600 else { continue }
                let relation: Relation
                if reference.kind == .heartRate, reference.start >= round.start, reference.end <= round.end {
                    relation = .inside
                } else if reference.kind == .ecg, duration >= 8, referenceDuration >= 8,
                          overlap / duration >= 0.9, overlap / referenceDuration >= 0.9 {
                    relation = .similarWindow
                } else { relation = .independent }
                let rank = relation == .independent ? 1 : 0
                let distance = abs(reference.start.addingTimeInterval(referenceDuration / 2)
                    .timeIntervalSince(round.start.addingTimeInterval(duration / 2)))
                guard distance.isFinite, distance <= 600 else { continue }
                candidates.append(.init(match: .init(roundIndex: index, optical: round, reference: reference,
                    relation: relation, overlapSeconds: overlap, gapSeconds: gap), rank: rank, midpointDistance: distance))
            }
        }
        // Prefer within/near-identical windows, then nearest midpoints; ties
        // are deterministic and independent of numerical heart rate.
        candidates.sort {
            if $0.rank != $1.rank { return $0.rank < $1.rank }
            if $0.midpointDistance != $1.midpointDistance { return $0.midpointDistance < $1.midpointDistance }
            if $0.match.roundIndex != $1.match.roundIndex { return $0.match.roundIndex < $1.match.roundIndex }
            return $0.match.reference.id.uuidString < $1.match.reference.id.uuidString
        }
        var seenReferences: Set<UUID> = [], seenSlots: Set<String> = []
        var result: [Match] = []
        for candidate in candidates {
            let match = candidate.match
            guard !seenReferences.contains(match.reference.id), !seenSlots.contains(match.id) else { continue }
            seenReferences.insert(match.reference.id); seenSlots.insert(match.id); result.append(match)
        }
        return result.sorted {
            $0.roundIndex == $1.roundIndex ? $0.reference.kind.rawValue < $1.reference.kind.rawValue : $0.roundIndex < $1.roundIndex
        }
    }
}
