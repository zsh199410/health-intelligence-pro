import SwiftUI
import Charts
import HealthCore

struct PulseWaveformComparisonView: View {
    let entries: [PulseArchive.Entry]
    @State private var phase = false
    private var records: [PulseWaveformComparison.Record] { PulseWaveformComparison.records(entries) }
    private func label(_ record: PulseWaveformComparison.Record) -> String {
        let index = records.firstIndex(where: { $0.id == record.id }) ?? 0
        return "\(index + 1) · \(record.optical.hand?.rawValue ?? "未标记") · \(record.trace.channel)"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("对照坐标", selection: $phase) {
                Text("原始时间").tag(false)
                Text("周期形态").tag(true)
            }.pickerStyle(.segmented)
            if phase {
                phaseChart
            } else {
                Chart {
                    ForEach(records) { record in
                        ForEach(Array(record.trace.segments.enumerated()), id: \.offset) { i, segment in
                            ForEach(segment, id: \.seconds) { point in
                                LineMark(x: .value("采集秒", point.seconds), y: .value("相机亮度", point.intensity), series: .value("连续段", record.id.uuidString + "-\(i)"))
                                    .foregroundStyle(by: .value("记录", label(record)))
                                if segment.count == 1 {
                                    PointMark(x: .value("采集秒", point.seconds), y: .value("相机亮度", point.intensity))
                                        .foregroundStyle(by: .value("记录", label(record)))
                                }
                            }
                        }
                    }
                }
                .chartXAxisLabel("各次采集起点后的秒数")
                .chartYAxisLabel("归一化相机亮度")
                .frame(height: 220)
                .accessibilityLabel("多条真实原始波形叠加，断点分段，采集时间见下方")
            }
            if records.count != entries.count {
                Label("\(entries.count - records.count) 条记录缺少可验证的完整波形，未叠加。", systemImage: "info.circle")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(records) { record in
                VStack(alignment: .leading, spacing: 4) {
                    Text(label(record)).font(.subheadline.weight(.semibold))
                    Text(record.optical.start.formatted() + " · " + record.optical.rate.formatted(.number.precision(.fractionLength(1))) + " 次/分")
                        .font(.caption).foregroundStyle(.secondary)
                    Text("\(record.trace.points.count) 实际采样点 · \(record.trace.segments.count) 个连续片段").font(.caption)
                }.accessibilityElement(children: .combine)
            }
            Text(PulseWaveformComparison.note(for: records)).font(.footnote).foregroundStyle(.secondary)
        }
    }
    @ViewBuilder private var phaseChart: some View {
        let cycles = records.flatMap { PulseWaveformComparison.cycles($0).prefix(8) }
        if cycles.isEmpty {
            ContentUnavailableView("周期形态不可用", systemImage: "waveform.path",
                description: Text("需满足首批形态分析的采样、连续性及清晰搏动门槛。原始时间波形仍可查看。"))
        } else {
            Chart {
                ForEach(cycles) { cycle in
                    ForEach(cycle.points, id: \.originalSeconds) { point in
                        LineMark(x: .value("周期相位", point.phase), y: .value("单位高度", point.height), series: .value("实际搏动", cycle.id))
                            .foregroundStyle(by: .value("记录", records.first(where: { $0.id == cycle.recordID }).map(label) ?? "未知"))
                    }
                }
            }
            .chartXAxisLabel("周期相位 0–1")
            .chartYAxisLabel("反向光学亮度 / 本搏峰高")
            .frame(height: 220)
            .accessibilityLabel("实际搏动形态叠加，按原采样点显示")
            Text("每条记录最多展示前8个清晰连续搏动；只转换横轴相位并归一化本搏高度，不补采样点、不生成平均波形。未列入的记录不满足形态门槛。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct PulseWaveformLibraryComparisonView: View {
    let entries: [PulseArchive.Entry]
    @State private var first: UUID?
    @State private var second: UUID?
    private var chosen: [PulseArchive.Entry] { [first, second].compactMap { id in entries.first { $0.id == id } } }
    var body: some View {
        PulseScreen {
            PulsePanel("选择两次独立记录", symbol: "clock") {
                picker("记录一", selection: $first)
                picker("记录二", selection: $second)
                Text("历史对照保留实际日期、手别和通道，不把时间差异解释成治疗效果。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if chosen.count == 2, first != second {
                PulsePanel("原始波形对照", symbol: "waveform.path") { PulseWaveformComparisonView(entries: chosen) }
            } else {
                ContentUnavailableView("请选择两条不同记录", systemImage: "square.stack", description: Text("未保存完整波形的档案会明确标记不可用。"))
            }
        }.navigationTitle("历史波形对照")
    }
    private func picker(_ title: String, selection: Binding<UUID?>) -> some View {
        Picker(title, selection: selection) {
            Text("请选择").tag(nil as UUID?)
            ForEach(entries) { entry in
                Text(entry.optical.start.formatted() + " · " + (entry.optical.hand?.rawValue ?? "未标记")).tag(Optional(entry.id))
            }
        }
    }
}
