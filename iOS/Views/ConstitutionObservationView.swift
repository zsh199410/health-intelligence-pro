import SwiftUI
import HealthCore

struct ConstitutionObservationView: View {
    private typealias Observation = ConstitutionObservation
    @State private var answers: [Observation.Kind: Observation.Answer] = [:]
    @State private var records: [Observation.Record] = []
    @State private var notice: String?
    @State private var confirmClear = false
    private let source = URL(string: "https://openstd.samr.gov.cn/bzgk/std/newGbInfo?hcno=827D6D266BA52A2983F93638DA871028")!

    var body: some View {
        Form {
            Section("标准计分") {
                NavigationLink("GB/T 46939-2025 附录 A 计分器") { ConstitutionStandardScoreView() }
                Text("按正式表格逐项录入分值，不使用光学脉搏替代问卷。").font(.footnote)
            }
            Section("标准与使用边界") {
                Text("GB/T 46939-2025 中医体质分类与判定（2026 年 4 月 1 日实施）")
                Text("本页自我观察与标准计分器独立，标准题目原文使用授权仍待确认。本页为独立自我观察记录，不是国标问卷，不计算体质分、不输出体质判定，也不读取 PPG。").font(.footnote)
                Link("查看国家标准官方页面", destination: source)
            }
            Section("九类观察 · \(answers.count)/9") {
                ProgressView(value: Double(answers.count), total: 9)
                ForEach(Observation.Kind.allCases, id: \.self) { kind in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(kind.rawValue).font(.headline)
                        Text(kind.observationPrompt).font(.subheadline)
                        Picker("自我观察", selection: Binding(get: { answers[kind] }, set: { answers[kind] = $0 })) {
                            Text("未选择").tag(nil as Observation.Answer?)
                            ForEach(Observation.Answer.allCases, id: \.self) { answer in
                                Text(answer.rawValue).tag(Optional(answer))
                            }
                        }
                        .accessibilityLabel(kind.rawValue + "自我观察")
                    }
                }
                Button("保存观察记录") { save() }.disabled(answers.count != 9)
                Button("清除当前答案", role: .destructive) { answers = [:] }
                if let notice { Text(notice).font(.footnote) }
            }
            Section("本地观察历史") {
                if records.isEmpty { Text("暂无记录") }
                ForEach(records.reversed()) { record in
                    DisclosureGroup(record.date.formatted()) {
                        ForEach(Observation.Kind.allCases, id: \.self) { kind in
                            LabeledContent(kind.rawValue, value: record.answers[kind]?.rawValue ?? "未记录")
                        }
                        Text("非标准评分 · " + record.version).font(.caption)
                    }
                }
                if !records.isEmpty {
                    Button("删除全部观察记录", role: .destructive) { confirmClear = true }
                }
            }
        }
        .navigationTitle("体质自我观察")
        .task { load() }
        .confirmationDialog("删除全部本地观察记录？", isPresented: $confirmClear) {
            Button("删除", role: .destructive) { persist([]) }
            Button("取消", role: .cancel) {}
        }
    }

    private func fileURL() throws -> URL {
        var dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("ConstitutionObservation", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try dir.setResourceValues(values)
        return dir.appendingPathComponent("observation-v1.json")
    }
    private func readRecords() throws -> [Observation.Record] {
        let url = try fileURL()
        do { return try JSONDecoder().decode([Observation.Record].self, from: Data(contentsOf: url)) }
        catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError { return [] }
    }
    private func load() {
        do { records = try readRecords(); notice = nil }
        catch { notice = "历史读取失败，不覆盖原记录。" }
    }
    private func save() {
        guard let record = Observation.Record(date: Date(), answers: answers) else { return }
        do { var current = try readRecords(); current.append(record); persist(current) }
        catch { notice = "历史读取失败，未保存。" }
    }
    private func persist(_ current: [Observation.Record]) {
        do {
            try JSONEncoder().encode(current).write(to: fileURL(), options: [.atomic, .completeFileProtection])
            records = current; notice = "本地记录已更新；未生成体质判定。"
        } catch { notice = "保存失败，原记录未覆盖。" }
    }
}
