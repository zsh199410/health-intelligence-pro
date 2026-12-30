import SwiftUI
import HealthCore

struct PulseOrganKnowledgeView: View {
    @State private var query = ""
    @Environment(\.dynamicTypeSize) private var textSize
    var body: some View {
        PulseScreen {
            PulsePanel("传统脏腑理论", symbol: "figure.stand") {
                HStack(alignment: .center, spacing: 20) {
                    Image(systemName: "figure.stand").font(.largeTitle).foregroundStyle(.teal).accessibilityHidden(true)
                    Text("五脏六腑是传统功能概念。示意只帮助查阅，不能等同于现代器官检查。")
                        .font(.title3.weight(.semibold))
                }
                Text("本页没有器官评分或检测结果。手机与手表不能测出脏腑虚实、肝肾功能或脏腑疾病。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(PulseOrganKnowledge.Group.allCases, id: \.self) { group in
                PulsePanel(group.rawValue, symbol: "book.closed") {
                    LazyVGrid(columns: textSize.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 16) {
                        ForEach(PulseOrganKnowledge.search(query).filter { $0.group == group }) { entry in
                            NavigationLink {
                                PulseScreen {
                                    PulsePanel(entry.name + " · 传统概念", symbol: "book") { Text(entry.theory).font(.title3) }
                                    PulsePanel("可以记录的实际感受", symbol: "square.and.pencil") { Text(entry.observation) }
                                    PulsePanel("医学证据边界", symbol: "stethoscope") {
                                        Text("没有可验证的本脏腑直接测量。不得从指尖脉搏波、HRV、血氧或ECG推断该器官正常或异常。")
                                        Text("传统理论学习来源：《黄帝内经》藏象、脉要相关论述及现代《中医基础理论》藏象章节；不同医家解释有差异。")
                                            .font(.footnote).foregroundStyle(.secondary)
                                    }
                                }.navigationTitle(entry.name)
                            } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(entry.name).font(.title2.bold())
                                    Text(entry.theory).font(.caption).foregroundStyle(.secondary)
                                }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
                                    .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
        }.navigationTitle("五脏六腑")
            .searchable(text: $query, prompt: "搜索脏腑或传统概念")
    }
}

struct PulseWholeHealthView: View {
    let optical: PulseMeasurementSession.Optical?
    let watch: [PulseMeasurementSession.Metric: PulseMeasurementSession.Sample]
    let ecgRate: Double?
    let ecgDate: Date?
    let ecgSource: String?

    private let metrics: [(PulseMeasurementSession.Metric, String, String)] = [
        (.heartRate, "Watch 心率", "次/分"), (.hrvSDNN, "HRV SDNN", "毫秒"),
        (.oxygenSaturation, "血氧", "%"), (.respiratoryRate, "呼吸频率", "次/分")
    ]
    private var snapshotText: String {
        var lines = ["全身健康观测 · 独立记录快照"]
        if let optical {
            lines.append("光学脉率：\(optical.rate.formatted(.number.precision(.fractionLength(1)))) 次/分 · \(optical.start.formatted())")
        } else { lines.append("光学脉率：暂无记录") }
        for (metric, title, unit) in metrics {
            if let sample = watch[metric] {
                lines.append("\(title)：\(sample.value.formatted(.number.precision(.fractionLength(1)))) \(unit) · \(sample.sourceLabel) · \(sample.end.formatted())")
            } else { lines.append("\(title)：暂无记录") }
        }
        if let ecgRate, let ecgDate {
            lines.append("ECG 平均心率：\(ecgRate.formatted(.number.precision(.fractionLength(1)))) 次/分 · \(ecgSource ?? "来源未显示") · \(ecgDate.formatted())")
            if let optical {
                lines.append("光学与 ECG 绝对差：\(abs(optical.rate - ecgRate).formatted(.number.precision(.fractionLength(1)))) 次/分（不同时间的独立对照）")
            }
        } else { lines.append("ECG：暂无记录") }
        lines.append("各项来自独立时间及设备；缺失不代表正常。此报告不判断疾病、五脏六腑或中医体质。")
        return lines.joined(separator: "\n")
    }
    var body: some View {
        List {
            Section("心血管与呼吸 · 最近记录") {
                if let optical {
                    LabeledContent("光学脉率", value: "\(optical.rate.formatted(.number.precision(.fractionLength(1)))) 次/分")
                    Text(optical.start.formatted()).font(.caption).foregroundStyle(.secondary)
                } else { LabeledContent("光学脉率", value: "暂无记录") }
                ForEach(metrics, id: \.0) { metric, title, unit in
                    VStack(alignment: .leading, spacing: 4) {
                        LabeledContent(title, value: watch[metric].map { "\($0.value.formatted(.number.precision(.fractionLength(1)))) \(unit)" } ?? "暂无记录")
                        if let sample = watch[metric] {
                            Text(sample.sourceLabel + " · " + sample.end.formatted()).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                LabeledContent("ECG 平均心率", value: ecgRate.map { "\($0.formatted(.number.precision(.fractionLength(1)))) 次/分" } ?? "暂无记录")
                if let ecgDate { Text((ecgSource ?? "记录来源未显示") + " · " + ecgDate.formatted()).font(.caption).foregroundStyle(.secondary) }
                Text("此处为进入页面时的最新记录快照，不代表同一时刻或整体健康评分。返回中心刷新。").font(.footnote).foregroundStyle(.secondary)
            }
            Section("分享观测报告") {
                ShareLink(item: snapshotText) { Label("分享当前真实指标快照", systemImage: "square.and.arrow.up") }
                Text("仅主动分享；不自动加入症状日记或体质记录。").font(.footnote).foregroundStyle(.secondary)
            }
            Section("实际健康记录") {
                NavigationLink {
                    PulseAdditionalHealthView()
                } label: {
                    Label("血压、血糖、体温、体成分与睡眠", systemImage: "heart.text.square")
                }
                Text("独立读取 Apple 健康已记录数据；不从 PPG 计算。").font(.footnote).foregroundStyle(.secondary)
            }
            Section("其他健康维度") {
                NavigationLink("日常症状与感受记录") { PulseWellnessDiaryView() }
                NavigationLink("九种体质自我观察") { ConstitutionObservationView() }
                NavigationLink("五脏六腑理论") { PulseOrganKnowledgeView() }
                NavigationLink("二十八脉知识") { PulseKnowledgeView() }
                Text("血压、血糖、睡眠、体温、肝肾功能等不能由本次光学脉搏直接推算。肝肾功能需要独立医学检查。未记录的测量不得显示为正常。").font(.footnote)
            }
            Section("健康提示") {
                Text("持续或明显不适需要医学评估；突发胸痛、严重呼吸困难、昏厥或卒中征象应立即寻求急救，不等待把脉结果。").font(.footnote)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("全身健康观测")
    }
}

struct PulseWellnessDiaryView: View {
    private typealias Diary = PulseWellnessDiary
    @State private var answers: [Diary.Domain: Diary.Response] = [:]
    @State private var note = ""
    @State private var records: [Diary.Entry] = []
    @State private var message: String?
    @State private var pendingDelete: UUID?

    var body: some View {
        Form {
            Section("自我观察 · 非诊断") {
                Text("选择需要记录的项目，未选即未记录，不视为正常。").font(.footnote)
                ForEach(Diary.Domain.allCases, id: \.self) { domain in
                    Picker(domain.rawValue, selection: Binding(get: { answers[domain] }, set: { answers[domain] = $0 })) {
                        Text("未记录").tag(nil as Diary.Response?)
                        ForEach(Diary.Response.allCases, id: \.self) { response in
                            Text(response.rawValue).tag(Optional(response))
                        }
                    }
                }
                TextField("补充感受（最多 1000 字）", text: $note, axis: .vertical)
                Button("保存本地记录") { save() }
                    .disabled(answers.isEmpty && note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
            }
            Section("历史") {
                if records.isEmpty { Text("暂无记录").foregroundStyle(.secondary) }
                ForEach(records.reversed()) { record in
                    DisclosureGroup(record.date.formatted()) {
                        ForEach(Diary.Domain.allCases, id: \.self) { domain in
                            if let response = record.responses[domain] { LabeledContent(domain.rawValue, value: response.rawValue) }
                        }
                        if !record.note.isEmpty { Text(record.note) }
                        Button("删除此记录", role: .destructive) { pendingDelete = record.id }
                    }
                }
            }
        }
        .navigationTitle("日常健康记录")
        .task { reload() }
        .confirmationDialog("删除此本地记录？", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("删除", role: .destructive) {
                guard let id = pendingDelete else { return }
                do { var current = try read(); current.removeAll { $0.id == id }; try write(current); message = "记录已删除。" }
                catch { message = "删除失败，原记录未覆盖。" }
                pendingDelete = nil
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        }
    }
    private func fileURL() throws -> URL {
        var folder = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("PulseWellness", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        return folder.appendingPathComponent("diary-v1.json")
    }
    private func read() throws -> [Diary.Entry] {
        do { return try JSONDecoder().decode([Diary.Entry].self, from: Data(contentsOf: fileURL())) }
        catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError { return [] }
    }
    private func write(_ entries: [Diary.Entry]) throws {
        try JSONEncoder().encode(entries).write(to: fileURL(), options: [.atomic, .completeFileProtection])
        records = entries
    }
    private func reload() {
        do { records = try read() }
        catch { message = "读取失败，不覆盖原记录。" }
    }
    private func save() {
        guard let entry = Diary.Entry(date: Date(), responses: answers, note: note) else { return }
        do { var current = try read(); current.append(entry); try write(current); answers = [:]; note = ""; message = "本地记录已保存。" }
        catch { message = "保存失败，原记录未覆盖。" }
    }
}
