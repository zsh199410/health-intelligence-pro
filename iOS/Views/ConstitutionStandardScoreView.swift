import SwiftUI
import HealthCore

/// 九种体质问卷：题目直接内置、逐题点选，答完立即给出体质结果。
/// 计分走 GB/T 46939-2025 附录 A 转化分规则（HealthCore）。
struct ConstitutionStandardScoreView: View {
    private typealias C = ConstitutionStandardScore
    @State private var values: [C.Table: [Int: Int]] = [:]
    @State private var applicable: C.ApplicableItem?
    private let onSaved: ((ConstitutionStandardScore.Record) -> Void)?

    init(onSaved: ((ConstitutionStandardScore.Record) -> Void)? = nil) {
        self.onSaved = onSaved
    }
    @State private var records: [C.Record] = []
    @State private var message: String?
    @State private var result: C.Record?

    private let options = ["没有", "很少", "有时", "经常", "总是"]

    private func questions(_ table: C.Table) -> [String] {
        switch table {
        case .balanced:
            return ["您精力充沛吗？", "您容易疲乏吗？", "您闷闷不乐、情绪低沉吗？", "您怕冷、衣服比别人穿得多吗？"]
        case .qi:
            return ["您容易疲乏吗？", "您容易气短、呼吸短促吗？", "您容易心慌吗？"]
        case .yang:
            return ["您手脚发凉吗？", "您胃脘部、背部或腰膝部怕冷吗？", "您怕冷、衣服比别人穿得多吗？"]
        case .yin:
            return ["您感到手脚心发热吗？", "您感到口干咽燥、总想喝水吗？", "您大便干结吗？"]
        case .phlegm:
            return ["您感到胸闷或腹部胀满吗？", "您感到口中黏腻吗？", "您腹部肥满松软吗？"]
        case .dampHeat:
            return ["您面部或鼻部有油腻感或油亮发光吗？", "您口苦或口中有异味吗？",
                    applicable == .a6item3 ? "您带下色黄（白带颜色发黄）吗？" : "您阴囊部位潮湿吗？"]
        case .stasis:
            return ["您皮肤不知不觉出现青紫瘀斑吗？", "您两颧部有细微红丝吗？", "您容易忘事（健忘）吗？"]
        case .stagnation:
            return ["您闷闷不乐、情绪低沉吗？", "您容易精神紧张、焦虑不安吗？", "您多愁善感、感情脆弱吗？"]
        case .special:
            return ["您没有感冒时也会打喷嚏吗？", "您容易过敏（对药物、食物、气味、花粉等）吗？",
                    "您的皮肤容易起荨麻疹（风团、风疹块）吗？", "您的皮肤一抓就红、出现抓痕吗？"]
        }
    }

    private func indices(_ table: C.Table) -> [Int] {
        if table == .dampHeat { return [1, 2] + (applicable.map { [$0.rawValue] } ?? []) }
        return Array(1...table.count)
    }

    private func set(_ value: Int, table: C.Table, item: Int) {
        values[table, default: [:]][item] = value
        let pairs: [(C.Table, Int, C.Table, Int)] = [(.balanced, 2, .qi, 1), (.balanced, 3, .stagnation, 1), (.balanced, 4, .yang, 3)]
        for (a, ai, b, bi) in pairs {
            if table == a && item == ai { values[b, default: [:]][bi] = value }
            if table == b && item == bi { values[a, default: [:]][ai] = value }
        }
        result = nil
    }

    private var answers: [C.Table: [Int]] {
        Dictionary(uniqueKeysWithValues: C.Table.allCases.map { table in
            (table, indices(table).compactMap { values[table]?[$0] })
        })
    }
    private var completedCount: Int { answers.values.reduce(0) { $0 + $1.count } }

    private var mainTypes: [C.Result] {
        guard let result else { return [] }
        return C.highlighted(result)
    }

    var body: some View {
        Form {
            Section {
                Text("按近一年的感受逐题点选，答完 29 个计分项（26 道独立题，重复题自动同步）点「看我的体质结果」。体质由问卷判定，把脉结果在综合报告里对照展示。")
                    .font(.footnote)
                Picker("适用条目", selection: $applicable) {
                    Text("请选择").tag(nil as C.ApplicableItem?)
                    Text("女性条目").tag(Optional(C.ApplicableItem.a6item3))
                    Text("男性条目").tag(Optional(C.ApplicableItem.a6item4))
                }
                .pickerStyle(.segmented)
                .onChange(of: applicable) { _, _ in
                    values[.dampHeat]?[3] = nil
                    values[.dampHeat]?[4] = nil
                    result = nil
                }
                ProgressView(value: Double(completedCount), total: 29)
                Text("已完成 \(completedCount)/29 个计分项（重复题自动同步）").font(.caption)
            }
            if let result {
                Section("您的体质结果") {
                    if mainTypes.isEmpty {
                        Text("未达到判定阈值").font(.title3.bold())
                    } else {
                        Text(mainTypes.map(\.table.label).joined(separator: " + "))
                            .font(.title2.bold())
                        Text(mainTypes.first?.outcome == .tendency ? "倾向性体质（转化分 30–39）" : "判定体质（转化分 ≥40，平和质另按规则）")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    ForEach(result.results.sorted { $0.score > $1.score }) { row in
                        VStack(alignment: .leading, spacing: 4) {
                            LabeledContent(row.table.label, value: "\(row.score.formatted(.number.precision(.fractionLength(0)))) 分 · \(row.outcome.rawValue)")
                            ProgressView(value: row.score, total: 100)
                        }
                    }
                    Text("按 GB/T 46939-2025 转化分规则计算，可同时有多种偏颇体质；这是体质辨识参考，不是医学诊断。")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button(onSaved == nil ? "保存到健康档案" : "保存并返回身体报告") {
                        do {
                            var current = try PulseConstitutionScoreStore.read()
                            current.removeAll { $0.id == result.id }
                            current.append(result)
                            try PulseConstitutionScoreStore.write(current)
                            records = current
                            message = "已保存，综合报告会带上这次体质结果。"
                            onSaved?(result)
                        } catch { message = "保存失败，原档案未覆盖。" }
                    }
                }
            }
            ForEach(C.Table.allCases, id: \.self) { table in
                Section(table.label) {
                    ForEach(Array(zip(indices(table), questions(table))), id: \.0) { item, question in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(question)
                            Picker(question, selection: Binding(
                                get: { values[table]?[item] ?? 0 },
                                set: { if $0 > 0 { set($0, table: table, item: item) } }
                            )) {
                                ForEach(1...5, id: \.self) { n in Text(options[n - 1]).tag(n) }
                            }
                            .pickerStyle(.segmented)
                            .labelsHidden()
                        }
                        .padding(.vertical, 2)
                        .accessibilityIdentifier("constitution-item-\(table.rawValue)-\(item)")
                    }
                }
            }
            Section {
                Button(onSaved == nil ? "看我的体质结果" : "计算体质并返回报告") {
                    guard let applicable else { return }
                    result = C.Record(date: Date(), applicableItem: applicable, answers: answers)
                    message = result == nil ? "还有题目没答完，请补齐。" : nil
                    if let result, onSaved != nil {
                        do {
                            var current = try PulseConstitutionScoreStore.read()
                            current.removeAll { $0.id == result.id }; current.append(result)
                            try PulseConstitutionScoreStore.write(current)
                            records = current
                            onSaved?(result)
                        } catch { message = "保存失败，请重试，原档案未覆盖。" }
                    }
                }
                .disabled(applicable == nil || completedCount != 29)
                .accessibilityIdentifier("constitution-calculate")
                if completedCount != 29 {
                    Text("还差 \(29 - completedCount) 个计分项").font(.caption).foregroundStyle(.secondary)
                }
                if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
            }
            if !records.isEmpty {
                Section("历史结果") {
                    ForEach(records.reversed()) { record in
                        DisclosureGroup(record.date.formatted()) {
                            ForEach(record.results.sorted { $0.score > $1.score }) { row in
                                LabeledContent(row.table.label, value: "\(row.score.formatted(.number.precision(.fractionLength(0)))) 分 · \(row.outcome.rawValue)")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("九种体质辨识")
        .task { records = (try? PulseConstitutionScoreStore.read()) ?? [] }
    }
}
