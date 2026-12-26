import Foundation

/// Match only the exact accepted acquisition, never the most recent archive row.
public struct PulseAssessmentEvidence: Equatable, Sendable {
    public let round: PulseMeasurementSession.Optical
    public let recordID: UUID?
    public let trace: PulseArchive.Trace?
    public let features: PulseSignalFeatures?
    public let waveform: PulseArchive.WaveformSummary?

    public init(round: PulseMeasurementSession.Optical, entries: [PulseArchive.Entry]) {
        self.round = round
        let matches = entries.filter { $0.optical == round }
        guard round.hasValidMetadata, matches.count == 1, let entry = matches.first else {
            recordID = nil; trace = nil; features = nil; waveform = nil; return
        }
        recordID = entry.id
        let duration = round.end.timeIntervalSince(round.start)
        if let t = entry.trace, t.channel == round.channel,
           let validated = PulseArchive.Trace(channel: t.channel, points: t.points),
           let end = validated.points.last?.seconds, abs(end - duration) <= 0.01 {
            trace = validated
        } else { trace = nil }
        if let f = entry.signalFeatures, let validated = PulseSignalFeatures(intervalsSeconds: f.intervalsSeconds),
           validated.coverage(of: duration) != nil {
            features = validated
        } else { features = nil }
        if let w = entry.waveform, abs(w.duration - duration) <= 0.01,
           w.minimum >= 0, w.maximum <= 1 {
            waveform = PulseArchive.WaveformSummary(frameCount: w.frameCount, duration: w.duration, minimum: w.minimum, maximum: w.maximum)
        } else { waveform = nil }
    }
    public static func match(_ assessment: PulseAssessment, entries: [PulseArchive.Entry]) -> [Self] {
        guard assessment.outcome == .accepted || assessment.outcome == .inconsistent else { return [] }
        return assessment.rounds.map { Self(round: $0, entries: entries) }
    }
    public var textLines: [String] {
        func fmt(_ v: Double) -> String { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), v) }
        var lines = [
            "分析通道：\(round.channel)；检出峰数：\(round.peakCount)",
            "实际采集：\(fmt(round.end.timeIntervalSince(round.start))) 秒；覆盖：\(fmt(round.coverage*100))%",
            "峰间距变异系数：\(fmt(round.coefficientOfVariation*100))%"
        ]
        guard let recordID else { return lines + ["未找到唯一的本次原始档案，不补入其他波形。"] }
        lines.append("光学档案 ID：\(recordID.uuidString)")
        if let trace { lines.append("原始光学序列：\(trace.points.count) 点；\(trace.segments.count) 个连续片段。") }
        else { lines.append("原始光学序列不可用或未保存。") }
        if let waveform { lines.append("实际帧数：\(waveform.frameCount)") }
        if let features {
            lines.append("有效连续间期：\(features.intervalsSeconds.count) 个；中位间期：\(fmt(features.medianMilliseconds)) ms")
            lines.append("间期范围：\(fmt(features.minimumMilliseconds))–\(fmt(features.maximumMilliseconds)) ms")
            lines.append("连续分析段：\(fmt(features.segmentDuration)) 秒；段内变异：\(fmt(features.coefficientOfVariation*100))%")
            if let coverage = features.coverage(of: round.end.timeIntervalSince(round.start)) {
                lines.append("分析段占窗口：\(fmt(coverage*100))%")
            }
        } else { lines.append("有效间期明细不可用，不由脉率倒推。") }
        if let trace {
            lines += PulseWaveformMorphology.textLines(PulseWaveformMorphology.analyze(trace, referenceRate: round.rate))
        } else {
            lines.append("形态指标不可用：缺少本次完整原始波形。")
        }
        return lines
    }
}
