import SwiftUI
import Charts
import HealthCore

struct PulseStoredTraceView: View {
    let trace: PulseArchive.Trace
    let referenceRate: Double?
    init(trace: PulseArchive.Trace, referenceRate: Double? = nil) {
        self.trace = trace; self.referenceRate = referenceRate
    }
    private var apices: [PulseArchive.Trace.Point] {
        guard let referenceRate,
              case .available(let summary) = PulseWaveformMorphology.analyze(trace, referenceRate: referenceRate) else { return [] }
        return summary.beats.compactMap { beat in
            let seconds = beat.startSeconds + beat.riseSeconds
            return trace.points.min { abs($0.seconds - seconds) < abs($1.seconds - seconds) }
        }
    }
    @State private var selected: Double?
    private var closest: PulseArchive.Trace.Point? {
        guard let selected else { return nil }
        return trace.points.min { abs($0.seconds - selected) < abs($1.seconds - selected) }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Chart {
                ForEach(Array(trace.segments.enumerated()), id: \.offset) { index, segment in
                    ForEach(segment, id: \.seconds) { point in
                        LineMark(x: .value("采集秒", point.seconds), y: .value("亮度", point.intensity), series: .value("连续段", index))
                            .foregroundStyle(Color.red)
                        if segment.count == 1 {
                            PointMark(x: .value("采集秒", point.seconds), y: .value("亮度", point.intensity)).foregroundStyle(Color.red)
                        }
                    }
                }
                ForEach(apices, id: \.seconds) { point in
                    PointMark(x: .value("采集秒", point.seconds), y: .value("亮度", point.intensity))
                        .symbol(.diamond).foregroundStyle(Color.primary)
                }
                if let closest {
                    RuleMark(x: .value("选中时间", closest.seconds)).foregroundStyle(Color.secondary)
                    PointMark(x: .value("采集秒", closest.seconds), y: .value("亮度", closest.intensity)).foregroundStyle(Color.red)
                }
            }
            .chartXSelection(value: $selected)
            .chartXAxisLabel("采集时间（秒）")
            .chartYAxisLabel("相对亮度")
            .frame(height: 200)
            .accessibilityLabel("历史光学亮度曲线，非心电图")
            if let closest {
                Text("实际采样点：\(closest.seconds.formatted(.number.precision(.fractionLength(3)))) 秒 · \(closest.intensity.formatted(.number.precision(.fractionLength(4))))")
                    .font(.caption).monospacedDigit()
            }
            if !apices.isEmpty {
                Label("菱形：可辨识的反向光学搏动顶点（实际采样点）", systemImage: "diamond.fill")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("\(trace.points.count) 个原始亮度采样点 · \(trace.channel) 通道。断点保留，无插值；并非 ECG 或寸关尺脉象。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
