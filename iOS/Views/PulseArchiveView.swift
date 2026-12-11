import SwiftUI
import Charts
import HealthCore

struct PulseArchiveView: View {
    @State private var archive = PulseArchive()
    @State private var error: String?
    @State private var pendingDelete: UUID?
    @State private var limit = 10

    var body: some View {
        List {
            if let error { Section { Text(error).foregroundStyle(.secondary) } }
            if archive.entries.isEmpty {
                Section { ContentUnavailableView("暂无完整把脉档案", systemImage: "waveform.path", description: Text("有效采集且质量字段齐全时保存。旧版仅有脉率的记录仍在中心页。")) }
            } else {
                Section("趋势 · 实际采集时间") {
                    Picker("记录范围", selection: $limit) {
                        Text("10 次").tag(10)
                        Text("30 次").tag(30)
                        Text("全部").tag(Int.max)
                    }.pickerStyle(.segmented)
                    let recent = Array(archive.newestFirst.prefix(limit))
                    Text("共 \(recent.count) 条有效记录").font(.caption).foregroundStyle(.secondary)
                    Chart(recent) { entry in
                        PointMark(x: .value("时间", entry.optical.start), y: .value("光学脉率", entry.optical.rate))
                            .foregroundStyle(Color.red)
                    }
                    .chartYAxisLabel("次/分")
                    .frame(height: 180)
                    Text("实际记录点，不插值，不作诊断。").font(.caption).foregroundStyle(.secondary)
                    .accessibilityLabel("最近有效光学脉率趋势，具体数值见下方记录")
                }
                Section("档案") {
                    ForEach(archive.newestFirst) { entry in
                        DisclosureGroup {
                            LabeledContent("光学脉率", value: "\(entry.optical.rate.formatted(.number.precision(.fractionLength(1)))) 次/分")
                            LabeledContent("检出峰数", value: "\(entry.optical.peakCount)")
                            LabeledContent("峰间距变异系数", value: entry.optical.coefficientOfVariation.formatted(.percent.precision(.fractionLength(1))))
                            LabeledContent("通道", value: entry.optical.channel)
                            LabeledContent("指尖覆盖", value: entry.optical.coverage.formatted(.percent.precision(.fractionLength(1))))
                            LabeledContent("实际采集时长", value: "\(entry.optical.end.timeIntervalSince(entry.optical.start).formatted(.number.precision(.fractionLength(1)))) 秒")
                            if let wave = entry.waveform {
                                LabeledContent("波形摘要", value: "\(wave.frameCount) 帧 · \(wave.minimum.formatted(.number.precision(.fractionLength(3))))–\(wave.maximum.formatted(.number.precision(.fractionLength(3))))")
                            } else { Text("无波形摘要").foregroundStyle(.secondary) }
                            if let session = entry.session {
                                if let hr = session.baseline[.heartRate], hr.status == .synchronized, let sample = hr.sample {
                                    LabeledContent("Watch 基线心率", value: "\(sample.value.formatted(.number.precision(.fractionLength(1)))) 次/分")
                                    Text(sample.sourceLabel + " · " + sample.end.formatted()).font(.caption)
                                }
                                if let delta = session.opticalECGDifference, let ecg = session.ecg.sample {
                                    LabeledContent("ECG 心率", value: "\(ecg.value.formatted(.number.precision(.fractionLength(1)))) 次/分")
                                    LabeledContent("光学与 ECG 差值", value: "\(delta.formatted(.number.precision(.fractionLength(1)))) 次/分")
                                    Text(ecg.sourceLabel + " · " + ecg.end.formatted()).font(.caption)
                                } else { Text("无本次 ECG 对照").foregroundStyle(.secondary) }
                            }
                            NavigationLink { PulseReportView(entry: entry) } label: { Label("查看综合报告", systemImage: "doc.text") }
                            Button("删除此档案", role: .destructive) { pendingDelete = entry.id }
                        } label: {
                            VStack(alignment: .leading) {
                                Text("\(entry.optical.rate.formatted(.number.precision(.fractionLength(0)))) 次/分").font(.headline.monospacedDigit())
                                Text(entry.optical.start.formatted()).font(.caption)
                                Text(entry.session == nil ? "独立光学记录" : "联合流程档案").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("把脉档案")
        .task { reload() }
        .refreshable { reload() }
        .confirmationDialog("删除此本地档案？", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                guard let id = pendingDelete else { return }
                pendingDelete = nil
                do { try PulseLocalArchive.delete(id); reload() } catch { self.error = "删除失败，原档案保留。" }
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        }
    }
    private func reload() {
        do { archive = try PulseLocalArchive.load(); error = nil }
        catch { self.error = "档案读取失败；不会覆盖原文件。" }
    }
}
