import SwiftUI
import Charts
import HealthCore

struct PulseStoredTraceView: View {
    let trace: PulseArchive.Trace
    let referenceRate: Double?
    init(trace: PulseArchive.Trace, referenceRate: Double? = nil) {
        self.trace = trace; self.referenceRate = referenceRate
    }
    @State private var apices: [PulseArchive.Trace.Point] = []
    private func detectApices() -> [PulseArchive.Trace.Point] {
        guard let referenceRate,
              case .available(let summary) = PulseWaveformMorphology.analyze(trace, referenceRate: referenceRate) else { return [] }
        return summary.beats.compactMap { beat in
            let seconds = beat.startSeconds + beat.riseSeconds
            return trace.points.min { abs($0.seconds - seconds) < abs($1.seconds - seconds) }
        }
    }
    @State private var selected: Double?
    @State private var window = 0.0
    @State private var offset = 0.0
    private var duration: Double { trace.points.last?.seconds ?? 1 }
    private var visible: ClosedRange<Double> { window == 0 ? 0...duration : min(offset, max(0, duration - window))...min(duration, offset + window) }
    private var visibleSegments: [[PulseArchive.Trace.Point]] { trace.segments.map { $0.filter { visible.contains($0.seconds) } }.filter { !$0.isEmpty } }
    private var closest: PulseArchive.Trace.Point? {
        guard let selected else { return nil }
        return PulseWaveformCursor.sample(in: trace, at: selected)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("波形查看范围", selection: $window) {
                Text("全部").tag(0.0); Text("4秒").tag(4.0); Text("2秒").tag(2.0)
            }.pickerStyle(.segmented)
            .onChange(of: window) { _, _ in offset = 0; selected = nil }
            if window > 0 && duration > window {
                Slider(value: $offset, in: 0...max(0.001, duration - window)) {
                    Text("波形起始秒数")
                }.accessibilityValue(offset.formatted(.number.precision(.fractionLength(2))) + "秒")
            }
            Text("查看 " + visible.lowerBound.formatted(.number.precision(.fractionLength(2))) + "–" + visible.upperBound.formatted(.number.precision(.fractionLength(2))) + " 秒；原始数据未裁改。")
                .font(.caption).foregroundStyle(.secondary)
            Chart {
                ForEach(Array(visibleSegments.enumerated()), id: \.offset) { index, segment in
                    ForEach(segment, id: \.seconds) { point in
                        LineMark(x: .value("采集秒", point.seconds), y: .value("亮度", point.intensity), series: .value("连续段", index))
                            .foregroundStyle(Color.red)
                        if segment.count == 1 {
                            PointMark(x: .value("采集秒", point.seconds), y: .value("亮度", point.intensity)).foregroundStyle(Color.red)
                        }
                    }
                }
                ForEach(apices.filter { visible.contains($0.seconds) }, id: \.seconds) { point in
                    PointMark(x: .value("采集秒", point.seconds), y: .value("亮度", point.intensity))
                        .symbol(.diamond).foregroundStyle(Color.primary)
                }
                if let closest {
                    RuleMark(x: .value("选中时间", closest.seconds)).foregroundStyle(Color.secondary)
                    PointMark(x: .value("采集秒", closest.seconds), y: .value("亮度", closest.intensity)).foregroundStyle(Color.red)
                }
            }
            .chartXScale(domain: visible)
            .chartXSelection(value: $selected)
            .chartXAxisLabel("采集时间（秒）")
            .chartYAxisLabel("相对亮度")
            .frame(height: 200)
            .accessibilityLabel("历史光学亮度曲线，非心电图")
            if let closest {
                Text("实际采样点：\(closest.seconds.formatted(.number.precision(.fractionLength(3)))) 秒 · \(closest.intensity.formatted(.number.precision(.fractionLength(4))))")
                    .font(.caption).monospacedDigit()
            }
            if selected != nil && closest == nil { Text("此处为采样断点，不显示插值。 ").font(.caption) }
            HStack {
                Button("前一采样点") { moveCursor(-1) }
                Button("后一采样点") { moveCursor(1) }
            }.buttonStyle(.bordered).font(.caption)
            .accessibilityElement(children: .contain)
            if !apices.isEmpty {
                Label("菱形：可辨识的反向光学搏动顶点（实际采样点）", systemImage: "diamond.fill")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("\(trace.points.count) 个原始亮度采样点 · \(trace.channel) 通道。断点保留，无插值；并非 ECG 或寸关尺脉象。")
                .font(.caption).foregroundStyle(.secondary)
        }
        .onAppear { apices = detectApices() }
        .onChange(of: trace) { _, _ in apices = detectApices(); selected = nil; offset = 0 }
        .onChange(of: referenceRate) { _, _ in apices = detectApices() }
    }
    private func moveCursor(_ direction: Int) {
        let points = trace.points.filter { visible.contains($0.seconds) }
        guard !points.isEmpty else { return }
        let index = closest.flatMap { p in points.firstIndex(of: p) } ?? (direction > 0 ? -1 : points.count)
        selected = points[min(points.count - 1, max(0, index + direction))].seconds
    }
}
