import SwiftUI
import Charts
import HealthCore

struct ConstitutionStandardScoreView: View {
    private typealias C = ConstitutionStandardScore
    private let onSaved: ((C.Record) -> Void)?
    init(onSaved: ((ConstitutionStandardScore.Record) -> Void)? = nil) { self.onSaved = onSaved }
    @State private var draft = ConstitutionQuestionnaire.Draft()
    @State private var loaded = false
    @State private var canPersist = false
    @State private var records: [C.Record] = []
    @State private var legacyRecords: [C.Record] = []
    @State private var historyType = C.Table.balanced
    @State private var result: C.Record?
    @State private var message: String?
    @State private var showingHistory = false
    private let options = ["没有", "很少", "有时", "经常", "总是"]
    private var questions: [ConstitutionQuestionnaire.Question] { ConstitutionQuestionnaire.questions(applicable: draft.applicable) }
    var body: some View {
        PulseScreen {
            PulsePanel("九种体质辨识", symbol: "leaf") {
                Text("回顾近一年的感受").font(.title2.bold())
                Text("26道独立题，重复计分项自动同步。进度仅保存在本机，可稍后继续。")
                    .foregroundStyle(.secondary)
                ProgressView(value: Double(draft.values.count), total: Double(questions.count))
                    .accessibilityLabel("问卷进度").accessibilityValue("已答\(draft.values.count)，共\(questions.count)题")
                Text("已答 \(draft.values.count) / \(questions.count)").font(.caption.monospacedDigit())
                Picker("适用条目", selection: Binding(get: { draft.applicable }, set: { value in
                    draft.applicable = value; draft.values.removeValue(forKey: "applicable"); result = nil
                })) {
                    Text("请选择适用条目").tag(nil as C.ApplicableItem?)
                    Text("女性条目（带下）").tag(Optional(C.ApplicableItem.a6item3))
                    Text("男性条目（阴囊）").tag(Optional(C.ApplicableItem.a6item4))
                }
            }
            if let result {
                PulsePanel("本次问卷结果", symbol: "chart.bar.xaxis") {
                    ConstitutionResultCard(record: result)
                    Button(onSaved == nil ? "保存到健康档案" : "保存并返回身体报告") { save(result) }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                        .accessibilityIdentifier("constitution-save")
                }
            } else if draft.applicable != nil {
                PulsePanel("第 \(draft.step + 1) 题 / \(questions.count)", symbol: "list.clipboard") {
                    let question = questions[draft.step]
                    Text(question.text).font(.title2.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    ForEach(1...5, id: \.self) { score in
                        Button {
                            draft.values[question.id] = score
                            draft.modifiedAt = Date()
                        } label: {
                            HStack {
                                Text(options[score - 1]).foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: draft.values[question.id] == score ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(draft.values[question.id] == score ? Color.teal : Color.secondary)
                            }.padding(14).frame(minHeight: 48)
                                .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                        }.buttonStyle(.plain)
                            .accessibilityLabel(options[score - 1])
                            .accessibilityValue(draft.values[question.id] == score ? "已选择" : "未选择")
                            .accessibilityIdentifier("constitution-answer-\(score)")
                    }
                    HStack {
                        Button("上一题") { draft.step -= 1 }.disabled(draft.step == 0)
                        Spacer()
                        Button(draft.step == questions.count - 1 ? "检查未答题" : "下一题") {
                            if draft.step < questions.count - 1 { draft.step += 1 }
                            else if let index = questions.firstIndex(where: { draft.values[$0.id] == nil }) { draft.step = index }
                        }.disabled(draft.values[question.id] == nil)
                        .accessibilityIdentifier("constitution-next")
                    }
                    if draft.values.count == questions.count {
                        Button("看我的体质结果") { calculate() }
                            .buttonStyle(.borderedProminent).controlSize(.large)
                            .accessibilityIdentifier("constitution-calculate")
                    }
                }
            }
            if let message { Label(message, systemImage: "info.circle").font(.footnote).foregroundStyle(.secondary) }
            PulsePanel("档案与依据", symbol: "tray") {
                Button("查看体质历史与变化") { showingHistory = true }
                Text("标准适用范围面向相关医疗、公卫、科研、教学及健康产业工作；本App自填结果用于个人记录，不替代专业体质判定。")
                    .font(.footnote).foregroundStyle(.secondary)
                Text("不从光学脉搏推断体质；平和质与偏颇体质遵循不同判定条件，允许兼夹和倾向。").font(.footnote).foregroundStyle(.secondary)
                Link("国家标准官方目录", destination: URL(string: "https://std.samr.gov.cn/gb/search/gbDetailed?id=473EBB99D729455EE06397BE0A0ABB9A")!)
                Button("重新开始问卷", role: .destructive) {
                    draft = .init(); result = nil
                    do { try PulseConstitutionScoreStore.removeDraft(); canPersist = true }
                    catch { message = "草稿清除失败，未覆盖原文件。" }
                }
            }
        }
        .navigationTitle("九种体质辨识")
        .task { load() }
        .onChange(of: draft) { _, value in
            guard loaded, canPersist else { return }
            do { try PulseConstitutionScoreStore.writeDraft(value) }
            catch { message = "草稿保存失败，请保持本页并稍后重试。" }
        }
        .sheet(isPresented: $showingHistory) {
            NavigationStack {
                List {
                    if records.isEmpty && legacyRecords.isEmpty { ContentUnavailableView("暂无已保存问卷", systemImage: "leaf") }
                    if records.count >= 2 {
                        Section("同一题目版本的变化") {
                            Picker("观察体质", selection: $historyType) { ForEach(C.Table.allCases, id: \.self) { Text($0.label).tag($0) } }
                            Chart(records) { record in
                                if let row = record.results.first(where: { $0.table == historyType }) {
                                    PointMark(x: .value("问卷日期", record.date), y: .value("转化分", row.score)).foregroundStyle(Color.teal)
                                }
                            }.chartYScale(domain: 0...100).frame(height: 180)
                            Text("仅显示同版本实际问卷点，不插值，不把分数变化解释为疗效。").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    if !legacyRecords.isEmpty {
                        Section("旧版或未通过核验的问卷 · 原档保留") {
                            Text("此前部分条目与正式附录不符。旧答案不能自动转换成新版结果，请重新填写；原文件未删除。").font(.footnote)
                            ForEach(legacyRecords) { record in
                                Text(record.date.timeIntervalSince1970.isFinite ? record.date.formatted() : "时间异常记录").font(.caption)
                            }
                        }
                    }
                    ForEach(records.sorted { $0.date > $1.date }) { record in
                        DisclosureGroup(record.date.formatted()) { ConstitutionResultCard(record: record) }
                    }
                }.navigationTitle("体质历史")
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { showingHistory = false } } }
            }
        }
    }
    private func calculate() {
        guard let applicable = draft.applicable,
              let answers = ConstitutionQuestionnaire.answers(draft.values, applicable: applicable),
              let record = C.Record(date: Date(), applicableItem: applicable, answers: answers) else {
            message = "题目不完整或映射校验失败，不生成结果。"; return
        }
        result = record; message = nil
    }
    private func save(_ record: C.Record) {
        do {
            var current = try PulseConstitutionScoreStore.read()
            current.removeAll { $0.id == record.id }; current.append(record)
            try PulseConstitutionScoreStore.write(current); updateHistory(current)
            try PulseConstitutionScoreStore.removeDraft()
            message = "已保存至本地，可在身体报告中关联。"; onSaved?(record)
        } catch { message = "保存未完成，原档案未覆盖。" }
    }
    private func updateHistory(_ all: [C.Record]) {
        let groups = C.partition(all, through: Date())
        records = groups.verified; legacyRecords = groups.unverified
    }
    private func load() {
        guard !loaded else { return }
        do {
            let all = try PulseConstitutionScoreStore.read()
            updateHistory(all)
            if let saved = try PulseConstitutionScoreStore.readDraft() { draft = saved; message = "已恢复本机草稿。" }
            canPersist = true
        } catch { message = "历史或草稿读取失败，原文件未覆盖；可明确选择重新开始。" }
        loaded = true
    }
}
