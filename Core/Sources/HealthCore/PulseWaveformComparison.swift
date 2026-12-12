import Foundation

/// Original-point overlays. Elapsed/phase axes are display transforms, never
/// physiological synchronization, resampling or an averaged synthetic waveform.
public enum PulseWaveformComparison {
    public struct Record: Identifiable, Equatable, Sendable {
        public let id: UUID
        public let optical: PulseMeasurementSession.Optical
        public let trace: PulseArchive.Trace
        public init?(entry: PulseArchive.Entry) {
            let evidence = PulseAssessmentEvidence(round: entry.optical, entries: [entry])
            guard let trace = evidence.trace else { return nil }
            id = entry.id; optical = entry.optical; self.trace = trace
        }
    }
    public struct PhasePoint: Equatable, Sendable {
        public let phase: Double
        public let height: Double
        public let originalSeconds: Double
    }
    public struct Cycle: Identifiable, Equatable, Sendable {
        public let recordID: UUID
        public let start: Double
        public let points: [PhasePoint]
        public var id: String { recordID.uuidString + ":" + String(start) }
    }
    public static func records(_ entries: [PulseArchive.Entry]) -> [Record] {
        // Duplicate identities are ambiguous rather than silently overwritten.
        let grouped = Dictionary(grouping: entries, by: \.id)
        return entries.filter { grouped[$0.id]?.count == 1 }.compactMap(Record.init)
    }
    public static func cycles(_ record: Record) -> [Cycle] {
        guard case .available(let summary) = PulseWaveformMorphology.analyze(record.trace, referenceRate: record.optical.rate) else { return [] }
        return summary.beats.compactMap { beat in
            let points = record.trace.points.filter { $0.seconds >= beat.startSeconds - 0.000001 && $0.seconds <= beat.startSeconds + beat.periodSeconds + 0.000001 }
            guard let first = points.first, let last = points.last else { return nil }
            let baseline: (Double) -> Double = { phase in first.intensity + phase * (last.intensity - first.intensity) }
            let heights = points.map { baseline(($0.seconds - beat.startSeconds) / beat.periodSeconds) - $0.intensity }
            guard let height = heights.max(), height > 0 else { return nil }
            return Cycle(recordID: record.id, start: beat.startSeconds, points: zip(points, heights).map { point, value in
                PhasePoint(phase: min(1, max(0, (point.seconds - beat.startSeconds) / beat.periodSeconds)), height: value / height, originalSeconds: point.seconds)
            })
        }
    }
    public static func note(for records: [Record]) -> String {
        guard records.count >= 2 else { return "至少需要两条有完整原始波形的实际记录。" }
        let channels = Set(records.map { $0.trace.channel })
        if channels.count > 1 { return "记录通道不同；只可查看各自的原始亮度与时间，不能比较光学振幅大小。" }
        return "按各次采集起点对齐显示，不是同时测量；原始光学振幅受曝光、接触和压力影响，不用于比较脉力或血流量。"
    }
}
