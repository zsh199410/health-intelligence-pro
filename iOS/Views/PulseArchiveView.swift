import SwiftUI
import Charts
import HealthCore

struct PulseArchiveView: View {
    @State private var archive = PulseArchive()
    @State private var error: String?
    @State private var pendingDelete: UUID?
    @State private var pendingSeriesDelete: UUID?
    @State private var limit = 10
    @State private var handFilter: PulseMeasurementSession.MeasurementHand?
    private var filtered: [PulseArchive.Entry] { archive.newestFirst.filter { handFilter == nil || $0.optical.hand == handFilter } }

    var body: some View {
        List {
            if let error { Section { Text(error).foregroundStyle(.secondary) } }
            if !archive.completedPrecisionSeries.isEmpty {
                Section("精准把脉 · 整组历史") {
                    ForEach(archive.completedPrecisionSeries) { series in
                        DisclosureGroup(series.rounds.last?.end.formatted() ?? "时间未知") {
                            ForEach(Array(series.rounds.enumerated()), id: \.offset) { index, round in
                                LabeledContent("第 \(index + 1) 轮", value: "\(round.rate.formatted(.number.precision(.fractionLength(1)))) 次/分")
                            }
                            LabeledContent("测量手", value: series.rounds.first?.hand?.rawValue ?? "未标记")
                            LabeledContent("最大差值", value: series.spread.map { "\($0.formatted(.number.precision(.fractionLength(1)))) 次/分" } ?? "—")
                            LabeledContent("中位数", value: series.median.map { "\($0.formatted(.number.precision(.fractionLength(1)))) 次/分" } ?? "未通过重复性阈值")
                            Text("仅为实验重复性分析，不代表医学准确度。").font(.footnote)
                            ShareLink(item: series.rounds.enumerated().map { "第 \($0.offset + 1) 轮：\($0.element.rate.formatted(.number.precision(.fractionLength(1)))) 次/分，\($0.element.start.formatted())" }.joined(separator: "\n") + "\n" + "最大差值：\(series.spread?.formatted(.number.precision(.fractionLength(1))) ?? "—")；中位数：\(series.median?.formatted(.number.precision(.fractionLength(1))) ?? "未生成")；仅为实验重复性分析。") {
                                Label("分享整组记录", systemImage: "square.and.arrow.up")
                            }
                            Button("删除整组摘要", role: .destructive) { pendingSeriesDelete = series.id }
                        }
                    }
                }
            }
            if archive.entries.isEmpty {
                Section { ContentUnavailableView("暂无完整把脉档案", systemImage: "waveform.path", description: Text("有效采集且质量字段齐全时保存。旧版仅有脉率的记录仍在中心页。")) }
            } else {
                Section("趋势 · 实际采集时间") {
                    Picker("记录范围", selection: $limit) {
                        Text("10 次").tag(10)
                        Text("30 次").tag(30)
                        Text("全部").tag(Int.max)
                    }.pickerStyle(.segmented)
                    Picker("测量手筛选", selection: $handFilter) {
                        Text("全部").tag(nil as PulseMeasurementSession.MeasurementHand?)
                        ForEach(PulseMeasurementSession.MeasurementHand.allCases, id: \.self) {
                            Text($0.rawValue).tag(Optional($0))
                        }
                    }.pickerStyle(.segmented)
                    let recent = Array(filtered.prefix(limit))
                    Text("共 \(recent.count) 条有效记录").font(.caption).foregroundStyle(.secondary)
                    Chart(recent) { entry in
                        PointMark(x: .value("时间", entry.optical.start), y: .value("光学脉率", entry.optical.rate))
                            .foregroundStyle(by: .value("测量手", entry.optical.hand?.rawValue ?? "未标记"))
                    }
                    .chartYAxisLabel("次/分")
                    .frame(height: 180)
                    Text("实际记录点，不插值，不作诊断；尽量对照同一只手。").font(.caption).foregroundStyle(.secondary)
                    .accessibilityLabel("最近有效光学脉率趋势，具体数值见下方记录")
                }
                Section("左右手独立对照") {
                    NavigationLink { PulseHandComparisonView(entries: archive.newestFirst) } label: {
                        Label("选择左手与右手记录", systemImage: "arrow.left.arrow.right")
                    }
                }
                Section("档案") {
                    ForEach(filtered) { entry in
                        DisclosureGroup {
                            LabeledContent("测量手（本人标记）", value: entry.optical.hand?.rawValue ?? "未标记")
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
                            if let trace = entry.trace {
                                NavigationLink("查看历史波形") {
                                    List { Section("光学亮度序列") { PulseStoredTraceView(trace: trace) } }
                                        .navigationTitle("历史波形")
                                }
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
        .confirmationDialog("删除整组摘要？单轮档案仍保留。", isPresented: Binding(get: { pendingSeriesDelete != nil }, set: { if !$0 { pendingSeriesDelete = nil } })) {
            Button("删除摘要", role: .destructive) {
                guard let id = pendingSeriesDelete else { return }
                pendingSeriesDelete = nil
                do { try PulseLocalArchive.deletePrecision(id); reload() }
                catch { self.error = "删除失败，原档案保留。" }
            }
            Button("取消", role: .cancel) { pendingSeriesDelete = nil }
        }
        .confirmationDialog("删除此本地档案？关联整组摘要也会移除。", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), titleVisibility: .visible) {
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
