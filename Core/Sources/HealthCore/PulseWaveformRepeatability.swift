import Foundation

/// Describes dispersion of existing gated geometry, without inventing an
/// averaged wave, a clinical repeatability threshold or a pressure comparison.
public enum PulseWaveformRepeatability {
    public struct Summary: Equatable, Sendable {
        public let recordIDs: [UUID]
        public let periodRangeMilliseconds: Double
        public let riseFractionRange: Double
        public let widthFractionRange: Double
        public let areaFractionRange: Double
        public let minimumAdjacentSimilarity: Double
    }
    public enum Result: Equatable, Sendable {
        case available(Summary)
        case unavailable(String)
    }
    public static func analyze(_ entries: [PulseArchive.Entry], expectedRecordCount: Int? = nil) -> Result {
        if let expectedRecordCount, expectedRecordCount != entries.count {
            return .unavailable("整组轮次缺失，不以剩余成功轮次计算一致性。")
        }
        let records = PulseWaveformComparison.records(entries)
        guard records.count >= 2, records.count == entries.count else { return .unavailable("至少两条唯一且完整的实际波形；不跳过缺失记录来提高一致性。") }
        guard Set(records.map { $0.trace.channel }).count == 1 else { return .unavailable("通道不同，不输出跨通道形态离散度。") }
        guard records.allSatisfy({ $0.optical.hand != nil }), let first = records.first else { return .unavailable("请先明确每条采集的手别，不自动补标。") }
        let duration = first.optical.end.timeIntervalSince(first.optical.start)
        guard records.allSatisfy({ abs($0.optical.end.timeIntervalSince($0.optical.start) - duration) <= 2 }) else { return .unavailable("采集时长不匹配，不给形态重复性数值。") }
        for a in records {
            if records.contains(where: { b in a.id != b.id && a.optical.start < b.optical.end && a.optical.end > b.optical.start }) {
                return .unavailable("采集时间重叠，不能作为独立重复观察。")
            }
        }
        var summaries: [PulseWaveformMorphology.Summary] = []
        for record in records {
            guard case .available(let summary) = PulseWaveformMorphology.analyze(record.trace, referenceRate: record.optical.rate) else {
                return .unavailable("至少一条记录未通过原形态门槛；保留全部原始波形，不挑选好看的轮次。")
            }
            summaries.append(summary)
        }
        let periods = summaries.map { $0.median(\.periodSeconds) }
        let rise = summaries.map { median($0.beats.map { $0.riseSeconds / $0.periodSeconds }) }
        let width = summaries.map { median($0.beats.map { $0.halfHeightWidthSeconds / $0.periodSeconds }) }
        let area = summaries.map { median($0.beats.map { $0.normalizedAreaSeconds / $0.periodSeconds }) }
        return .available(Summary(recordIDs: records.map(\.id), periodRangeMilliseconds: range(periods)*1000,
            riseFractionRange: range(rise), widthFractionRange: range(width), areaFractionRange: range(area),
            minimumAdjacentSimilarity: summaries.map(\.adjacentSimilarity).min() ?? 0))
    }
    private static func range(_ values: [Double]) -> Double { (values.max() ?? 0) - (values.min() ?? 0) }
    private static func median(_ values: [Double]) -> Double {
        let s = values.sorted(); return (s[(s.count - 1)/2] + s[s.count/2])/2
    }
    public static func textLines(_ result: Result) -> [String] {
        switch result {
        case .unavailable(let reason): return ["跨记录形态比较不可用：" + reason]
        case .available(let summary):
            func f(_ value: Double) -> String { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value) }
            return ["\(summary.recordIDs.count) 条实际记录的中位几何特征范围：",
                "周期最大差 \(f(summary.periodRangeMilliseconds)) ms；上升时间占周期比例最大差 \(f(summary.riseFractionRange*100)) 个百分点。",
                "半高宽占周期比例最大差 \(f(summary.widthFractionRange*100)) 个百分点；单位高度面积/周期最大差 \(f(summary.areaFractionRange))。",
                "各记录相邻搏动相似度的最低值 \(f(summary.minimumAdjacentSimilarity))（1−归一化均方根差）。",
                "仅描述光学形状差异；没有临床通过阈值。接触、曝光、机型和姿势未控制，不解释为脉力、血压、血管弹性或脏腑差异。"]
        }
    }
}
