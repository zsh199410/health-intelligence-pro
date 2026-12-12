import Foundation

/// Experimental geometry of DC-normalized, inverted optical intensity. Not a
/// calibrated pressure/volume wave. All times use actual samples, without
/// interpolation. These research gates need paired device validation.
public enum PulseWaveformMorphology {
    public static let algorithmVersion = "optical-geometry-1"
    public enum Unavailable: String, Equatable, Sendable {
        case invalid = "数据或参考脉率无效"
        case sampling = "形态分析需至少 60 Hz，且相邻采样间隔不超过 25 ms"
        case discontinuous = "波形存在断点"
        case ambiguous = "未找到足够连续、清晰且与本次脉率一致的搏动"
    }
    public struct Beat: Equatable, Sendable {
        public let startSeconds: Double
        public let periodSeconds: Double
        public let riseSeconds: Double
        public let fallSeconds: Double
        public let halfHeightWidthSeconds: Double
        /// Integral of the unit-height wave, in seconds, not flow or volume.
        public let normalizedAreaSeconds: Double
        /// Optical excursion / local DC intensity. Dimensionless, not force.
        public let relativeAmplitude: Double
    }
    public struct Summary: Equatable, Sendable {
        public let beats: [Beat]
        public let maximumSampleGapSeconds: Double
        public let adjacentSimilarity: Double
        public var periodCV: Double {
            let periods = beats.map(\.periodSeconds)
            let mean = periods.reduce(0, +) / Double(periods.count)
            return sqrt(periods.reduce(0) { $0 + pow($1 - mean, 2) } / Double(periods.count)) / mean
        }
        public func median(_ key: KeyPath<Beat, Double>) -> Double {
            let values = beats.map { $0[keyPath: key] }.sorted()
            return (values[(values.count - 1) / 2] + values[values.count / 2]) / 2
        }
    }
    public enum Result: Equatable, Sendable { case available(Summary), unavailable(Unavailable) }

    public static func analyze(_ trace: PulseArchive.Trace, referenceRate: Double) -> Result {
        guard let valid = PulseArchive.Trace(channel: trace.channel, points: trace.points),
              referenceRate.isFinite, (40...180).contains(referenceRate),
              let last = valid.points.last, last.seconds >= 8 else { return .unavailable(.invalid) }
        let p = valid.points
        let gaps = zip(p.dropFirst(), p).map { $0.seconds - $1.seconds }
        guard let maximumGap = gaps.max(), maximumGap <= 0.15 else { return .unavailable(.discontinuous) }
        guard Double(p.count - 1) / last.seconds >= 59.5, maximumGap <= 0.025 else { return .unavailable(.sampling) }
        // Intensity maxima bound inverted optical pulses. Demand a single
        // prominent interior apex, rejecting ambiguous/plateau waveforms.
        let levels = p.map(\.intensity).sorted()
        let swing = levels[(levels.count - 1) * 9 / 10] - levels[(levels.count - 1) / 10]
        guard swing >= 0.002 else { return .unavailable(.ambiguous) }
        let lower = levels[(levels.count - 1) / 10] + swing * 0.25
        let upper = lower + swing * 0.5
        var armed = false
        var peak: Int?
        var boundaries: [Int] = []
        // Discard filter/exposure settling head, as in the rate estimator.
        for i in p.indices where p[i].seconds >= 1 {
            if p[i].intensity <= lower {
                if let peak { boundaries.append(peak) }
                peak = nil; armed = true
            } else if armed && p[i].intensity >= upper && p[i].intensity > (peak.map { p[$0].intensity } ?? -.infinity) {
                peak = i
            }
        }
        let period = 60 / referenceRate
        var beats: [Beat] = []
        var shapes: [[Double]] = []
        for (a, b) in zip(boundaries, boundaries.dropFirst()) {
            let duration = p[b].seconds - p[a].seconds
            // Do not delete an internal defect and splice disjoint clean runs.
            guard abs(duration - period) <= 0.20 * period else { return .unavailable(.ambiguous) }
            let dc = (p[a].intensity + p[b].intensity) / 2
            guard dc > 0.02 else { return .unavailable(.ambiguous) }
            let values = (a...b).map { i -> Double in
                let phase = (p[i].seconds - p[a].seconds) / duration
                let baseline = p[a].intensity + phase * (p[b].intensity - p[a].intensity)
                return baseline - p[i].intensity
            }
            guard let height = values.max(), height / dc >= 0.002,
                  let apex = values.firstIndex(of: height), apex > 1, apex < values.count - 2,
                  values.filter({ $0 >= height * 0.98 }).count <= max(2, values.count / 8) else { return .unavailable(.ambiguous) }
            // Several disconnected regions above half height do not describe a
            // reliably identifiable single pulse width.
            let above = values.indices.filter { values[$0] >= height / 2 }
            guard let first = above.first, let end = above.last,
                  above.count == end - first + 1 else { return .unavailable(.ambiguous) }
            var area = 0.0
            for j in 1..<values.count {
                guard values[j] >= -height * 0.1 else { return .unavailable(.ambiguous) }
                area += (max(0, values[j - 1]) + max(0, values[j])) / (2 * height) * (p[a+j].seconds - p[a+j-1].seconds)
            }
            beats.append(Beat(startSeconds: p[a].seconds, periodSeconds: duration,
                              riseSeconds: p[a+apex].seconds - p[a].seconds,
                              fallSeconds: p[b].seconds - p[a+apex].seconds,
                              halfHeightWidthSeconds: p[a+end].seconds - p[a+first].seconds,
                              normalizedAreaSeconds: area, relativeAmplitude: height / dc))
            // Phase comparison uses nearest real samples, only for a descriptor;
            // it never replaces or exports a resampled acquisition waveform.
            shapes.append((0..<32).map { bin in
                let target = Double(bin) / 31 * duration + p[a].seconds
                let index = (a...b).min { abs(p[$0].seconds - target) < abs(p[$1].seconds - target) } ?? a
                return values[index - a] / height
            })
        }
        guard beats.count >= 5,
              beats.reduce(0, { $0 + $1.periodSeconds }) >= 0.65 * (last.seconds - 1) else { return .unavailable(.ambiguous) }
        let similarities = zip(shapes, shapes.dropFirst()).map { left, right in
            let error = zip(left, right).reduce(0) { $0 + pow($1.0 - $1.1, 2) } / Double(left.count)
            return max(0, 1 - sqrt(error))
        }
        return .available(Summary(beats: beats, maximumSampleGapSeconds: maximumGap,
                                  adjacentSimilarity: similarities.reduce(0, +) / Double(similarities.count)))
    }

    public static func textLines(_ result: Result) -> [String] {
        func fmt(_ v: Double) -> String { String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), v) }
        var lines = ["光学形态实验描述 · \(algorithmVersion)"]
        switch result {
        case .unavailable(let reason): lines.append("形态指标不可用：\(reason.rawValue)。")
        case .available(let s):
            lines += ["清晰连续搏动：\(s.beats.count) 个；采样时间分辨率上限 \(fmt(s.maximumSampleGapSeconds * 1000)) ms",
                      "中位周期：\(fmt(s.median(\.periodSeconds) * 1000)) ms；周期变异系数：\(fmt(s.periodCV * 100))%",
                      "中位上升 / 下降时间：\(fmt(s.median(\.riseSeconds) * 1000)) / \(fmt(s.median(\.fallSeconds) * 1000)) ms",
                      "中位半高宽：\(fmt(s.median(\.halfHeightWidthSeconds) * 1000)) ms",
                      "中位单位高度波形面积：\(fmt(s.median(\.normalizedAreaSeconds))) s；相对光学振幅：\(fmt(s.median(\.relativeAmplitude) * 100))% DC",
                      "相邻搏动形态相似度（1−归一化均方根差）：\(fmt(s.adjacentSimilarity))"]
        }
        lines += ["重搏切迹和次级波峰：不可用，尚无经验证的辨识算法。",
                  "几何量基于反向光学亮度，不是压力、血流量、血管弹性或传统脉力；未经临床验证。"]
        return lines
    }
}
