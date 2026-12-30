import SwiftUI
import Charts
import HealthCore

struct PulseWaveformComparisonView: View {
    let entries: [PulseArchive.Entry]
    var expectedRecordCount: Int? = nil
    private var missingCount: Int { max(expectedRecordCount ?? entries.count, entries.count) - records.count }
    private var comparisonLines: [String] {
        if let expectedRecordCount, expectedRecordCount != entries.count { return ["跨轮形态比较不可用：缺少本次轮次，不以剩余成功轮次计算一致性。"] }
        return PulseWaveformRepeatability.textLines(PulseWaveformRepeatability.analyze(entries, expectedRecordCount: expectedRecordCount))
    }
    @State private var phase = false
    @State private var single = false
    @State private var selectedID: UUID?
    private var shownRecords: [PulseWaveformComparison.Record] {
        guard single else { return records }
        return [records.first { $0.id == selectedID } ?? records.first].compactMap { $0 }
    }
    private var records: [PulseWaveformComparison.Record] { PulseWaveformComparison.records(entries) }
    private func label(_ record: PulseWaveformComparison.Record) -> String {
        let index = records.firstIndex(where: { $0.id == record.id }) ?? 0
        return "\(index + 1) · \(record.optical.hand?.rawValue ?? "未标记") · \(record.trace.channel)"
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Toggle("逐条查看原始记录", isOn: $single)
            if single {
                Text("记录轮次").font(.subheadline.weight(.semibold))
                Picker("记录轮次", selection: $selectedID) {
                    Text("首条记录").tag(nil as UUID?)
                    ForEach(records) { record in Text(label(record)).tag(Optional(record.id)) }
                }
            }
            Picker("对照坐标", selection: $phase) {
                Text("原始时间").tag(false)
                Text("周期形态").tag(true)
            }.pickerStyle(.segmented)
            if phase {
                phaseChart
            } else {
                Chart(rawPoints) { point in
                    LineMark(x: .value("采集秒", point.x), y: .value("相机亮度", point.y), series: .value("连续段", point.series))
                        .foregroundStyle(by: .value("记录", point.label))
                    if point.isolated {
                        PointMark(x: .value("采集秒", point.x), y: .value("相机亮度", point.y))
                            .foregroundStyle(by: .value("记录", point.label))
                    }
                }
                .chartXAxisLabel("各次采集起点后的秒数")
                .chartYAxisLabel("归一化相机亮度")
                .frame(height: 220)
                .accessibilityLabel("多条真实原始波形叠加，断点分段，采集时间见下方")
            }
            if missingCount > 0 {
                Label("\(missingCount) 条记录缺少可验证的完整波形，未叠加。", systemImage: "info.circle")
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
            DisclosureGroup("几何特征跨记录差异") {
                ForEach(comparisonLines, id: \.self) { line in
                    Text(line).font(.footnote)
                }
            }
        }
    }
    private struct PlotPoint: Identifiable {
        let id: String
        let x: Double
        let y: Double
        let series: String
        let label: String
        let isolated: Bool
    }
    private var rawPoints: [PlotPoint] {
        var result: [PlotPoint] = []
        for record in shownRecords {
            let title = label(record)
            for (index, segment) in record.trace.segments.enumerated() {
                let series = record.id.uuidString + ":" + String(index)
                for point in segment {
                    result.append(PlotPoint(id: series + ":" + String(point.seconds), x: point.seconds, y: point.intensity,
                        series: series, label: title, isolated: segment.count == 1))
                }
            }
        }
        return result
    }
    private var phasePoints: [PlotPoint] {
        var result: [PlotPoint] = []
        for record in shownRecords {
            let title = label(record)
            for cycle in PulseWaveformComparison.cycles(record).prefix(8) {
                for point in cycle.points {
                    result.append(PlotPoint(id: cycle.id + ":" + String(point.originalSeconds), x: point.phase, y: point.height,
                        series: cycle.id, label: title, isolated: false))
                }
            }
        }
        return result
    }
    @ViewBuilder private var phaseChart: some View {
        let points = phasePoints
        if points.isEmpty {
            ContentUnavailableView("周期形态不可用", systemImage: "waveform.path",
                description: Text("需满足首批形态分析的采样、连续性及清晰搏动门槛。原始时间波形仍可查看。"))
        } else {
            Chart(points) { point in
                LineMark(x: .value("周期相位", point.x), y: .value("单位高度", point.y), series: .value("实际搏动", point.series))
                    .foregroundStyle(by: .value("记录", point.label))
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
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold))
        Picker(title, selection: selection) {
            Text("请选择").tag(nil as UUID?)
            ForEach(entries) { entry in
                Text(entry.optical.start.formatted() + " · " + (entry.optical.hand?.rawValue ?? "未标记")).tag(Optional(entry.id))
            }
        }.labelsHidden().accessibilityLabel(title)
        }
    }
}
