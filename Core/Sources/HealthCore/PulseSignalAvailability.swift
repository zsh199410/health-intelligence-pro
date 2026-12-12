import Foundation

/// Capability-specific evidence, not a success score or a replacement quality
/// gate. A rate can exist while raw morphology/pressure evidence is unavailable.
public struct PulseSignalAvailability: Equatable, Sendable {
    public struct Capability: Identifiable, Equatable, Sendable {
        public enum State: String, Sendable { case available = "有数据", unavailable = "不可用", limited = "有限证据" }
        public let id: String
        public let title: String
        public let state: State
        public let reason: String
    }
    public let capabilities: [Capability]
    public let sampleRateHz: Double?
    public let maximumGapMilliseconds: Double?
    public init(_ evidence: PulseAssessmentEvidence) {
        var items: [Capability] = []
        items.append(.init(id: "rate", title: "实验脉率", state: evidence.recordID == nil ? .limited : .available,
            reason: evidence.recordID == nil ? "流程有采集结果，缺少唯一原档案以核对；不是医学准确性认证。" : "来自本次采集流程接受的记录；不是医学准确性认证。"))
        if let trace = evidence.trace, let end = trace.points.last?.seconds, end > 0 {
            sampleRateHz = Double(trace.points.count - 1) / end
            maximumGapMilliseconds = zip(trace.points.dropFirst(), trace.points).map { ($0.seconds - $1.seconds) * 1000 }.max()
            items.append(.init(id: "raw", title: "原始波形", state: .available, reason: "\(trace.points.count) 个实际点，\(trace.segments.count) 个连续片段；断点不连接。"))
            switch PulseWaveformMorphology.analyze(trace, referenceRate: evidence.round.rate) {
            case .available(let summary):
                items.append(.init(id: "geometry", title: "实验形态", state: .available, reason: "\(summary.beats.count) 个清晰连续搏动；沿用 \(PulseWaveformMorphology.algorithmVersion) 门槛，非临床参考范围。"))
            case .unavailable(let reason):
                items.append(.init(id: "geometry", title: "实验形态", state: .unavailable, reason: reason.rawValue))
            }
        } else {
            sampleRateHz = nil; maximumGapMilliseconds = nil
            items.append(.init(id: "raw", title: "原始波形", state: .unavailable, reason: "未找到本次完整且通道、时长匹配的原始序列。"))
            items.append(.init(id: "geometry", title: "实验形态", state: .unavailable, reason: "缺少完整原始波形，不由脉率补造。"))
        }
        items.append(.init(id: "intervals", title: "有效间期", state: evidence.features == nil ? .unavailable : .available,
            reason: evidence.features == nil ? "没有可核验的连续间期明细。" : "仅为保存的光学连续分析段；不是 ECG RR 间期或临床 HRV。"))
        items.append(.init(id: "notch", title: "重搏切迹与次峰", state: .unavailable, reason: "尚无经配对参考验证的辨识算法；可见小峰不构成可靠生理标志。"))
        items.append(.init(id: "pressure", title: "压力与传统脉位", state: .unavailable, reason: "没有校准压力、寸关尺部位或深度传感器，不输出脉力或脏腑功能。"))
        capabilities = items
    }
    public var textLines: [String] {
        var lines: [String] = []
        if let hz = sampleRateHz, let gap = maximumGapMilliseconds {
            lines.append(String(format: "实际平均采样 %.2f Hz；最大相邻间隔 %.2f ms。平均频率不能掩盖抖动或断点，也不是准确度认证。", locale: Locale(identifier: "en_US_POSIX"), hz, gap))
        }
        return lines + capabilities.map { $0.title + " · " + $0.state.rawValue + "：" + $0.reason }
    }
}
