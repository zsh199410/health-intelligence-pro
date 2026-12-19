import SwiftUI
import HealthCore

struct PulseSnapshotComparisonView: View {
    let records: [PulseAssessmentSnapshot]
    @State private var currentID: UUID?
    @State private var previousID: UUID?
    private var current: PulseAssessmentSnapshot? { records.first { $0.id == currentID } }
    private var previous: PulseAssessmentSnapshot? { records.first { $0.id == previousID } }
    var body: some View {
        PulseScreen {
            PulsePanel("选择两份不可变快照", symbol: "doc.on.doc") {
                picker("较新报告", selection: $currentID)
                picker("较早报告", selection: $previousID)
                Text("只比较保存时的副本，不刷新旧报告、不重新读取 HealthKit。").font(.footnote)
            }
            if let current, let previous, current.id != previous.id, current.measuredAt > previous.measuredAt {
                PulsePanel("两次实际观测", symbol: "clock") {
                    Text("较新：" + current.measuredAt.formatted() + " · " + current.outcomeLabel)
                    Text("较早：" + previous.measuredAt.formatted() + " · " + previous.outcomeLabel)
                    if let delta = PulseHistoryComparison.snapshotRateDifference(current: current, previous: previous) {
                        Text("光学脉率差：" + delta.formatted(.number.precision(.fractionLength(1))) + " 次/分").font(.title3.bold())
                        Text("同手、同通道、同模式及相近时长的独立记录。机型、姿势、曝光和接触条件未核验，差值不证明身体改善或恶化。")
                    } else {
                        Text("脉率差不可用：两份报告需有效脉率、同手同通道同模式、时长相差不超过2秒且采集不重叠；失败报告不借用历史值。")
                    }
                    if let now = current.tendencyPrimary, let before = previous.tendencyPrimary {
                        Text("体质倾向变化：" + before + " → " + now
                            + (now == before ? "（倾向未变）" : "（倾向已变）"))
                            .font(.title3.bold())
                        if let nowScore = current.tendencyScore, let beforeScore = previous.tendencyScore {
                            Text("主倾向分数：" + String(format: "%.0f", beforeScore) + " → " + String(format: "%.0f", nowScore)
                                + "。倾向为实测推测，单次变化可能来自测量条件，长期多次更可靠。")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    } else {
                        Text("至少一份报告保存于 Build 56 之前、无结构化倾向记录，倾向变化不可用；原文报告仍可回看。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    if let a = current.constitution, let b = previous.constitution {
                        let changes = PulseHistoryComparison.constitutionChanges(current: a, previous: b)
                        if changes.isEmpty { Text("问卷不可对照：可能为同一份问卷、日期顺序不符或版本未核验。") }
                        ForEach(changes) { item in
                            LabeledContent(item.table.label, value: item.before.formatted(.number.precision(.fractionLength(1))) + " → " + item.after.formatted(.number.precision(.fractionLength(1))))
                        }
                        Text("问卷回顾窗口可能重叠，不据转化分变化推断治疗效果。").font(.footnote)
                    } else { Text("至少一份快照没有可核验问卷副本，不用当前问卷补写旧报告。") }
                }
                PulsePanel("原始报告与实际波形", symbol: "waveform.path") {
                    NavigationLink("阅读较新报告") { PulseAssessmentSnapshotView(snapshot: current) }
                    NavigationLink("阅读较早报告") { PulseAssessmentSnapshotView(snapshot: previous) }
                    Text("原始波形、采样断点、问卷图及 PDF 在各自快照保留，不生成拼接或平均后的伪波形。")
                }
            } else {
                ContentUnavailableView("请选择两份不同日期的报告", systemImage: "doc.on.doc", description: Text("将较新的放在上方。没有保存记录时，可在测量后的报告中主动保存。"))
            }
        }.navigationTitle("历史报告对比")
        .onAppear {
            let sorted = records.filter(\.isValid).sorted { $0.measuredAt > $1.measuredAt }
            if currentID == nil { currentID = sorted.first?.id }
            if previousID == nil, sorted.count > 1 { previousID = sorted[1].id }
        }
    }
    private func picker(_ title: String, selection: Binding<UUID?>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold))
            Picker(title, selection: selection) {
            Text("请选择").tag(nil as UUID?)
            ForEach(records.filter(\.isValid)) { item in
                Text(item.measuredAt.formatted() + " · " + item.outcomeLabel).tag(Optional(item.id))
            }
            }.labelsHidden().accessibilityLabel(title)
        }
    }
}
