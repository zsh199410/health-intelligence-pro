import SwiftUI
import HealthCore

struct ConstitutionStandardScoreView: View {
    private typealias C = ConstitutionStandardScore
    @State private var values: [C.Table: [Int: Int]] = [:]
    @State private var applicable: C.ApplicableItem?
    @State private var records: [C.Record] = []
    @State private var message: String?
    @State private var pendingDelete: UUID?
    @State private var result: C.Record?
    private let official = URL(string: "https://openstd.samr.gov.cn/bzgk/std/newGbInfo?hcno=827D6D266BA52A2983F93638DA871028")!
    private let copy = URL(string: "https://www.sznha.cn/wp-content/uploads/GBT46939-2025.pdf#page=13")!

    private func indices(_ table: C.Table) -> [Int] {
        if table == .dampHeat { return [1, 2] + (applicable.map { [$0.rawValue] } ?? []) }
        return Array(1...table.count)
    }
    private func set(_ value: Int?, table: C.Table, item: Int) {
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
    var body: some View {
        Form {
            Section("GB/T 46939-2025 · 第 5 章及附录 A") {
                Text("请先打开正式标准附录 A，按近一年感受作答，将每个表格的 1–5 原始等级录入。这里不复制标准题目，不是自动把脉判定。").font(.footnote)
                Link("国家标准官方页面", destination: official)
                Link("公开 PDF 副本 · 附录 A", destination: copy)
                Picker("A.6 适用条目", selection: $applicable) {
                    Text("请选择").tag(nil as C.ApplicableItem?)
                    Text("第 3 项（标准女性条目）").tag(Optional(C.ApplicableItem.a6item3))
                    Text("第 4 项（标准男性条目）").tag(Optional(C.ApplicableItem.a6item4))
                }
                .onChange(of: applicable) { _, _ in result = nil }
                ProgressView(value: Double(completedCount), total: 29)
                Text("已录入 \(completedCount)/29 个表格计分项（重复题自动同步）").font(.caption)
            }
            ForEach(C.Table.allCases, id: \.self) { table in
                Section("A.\(table.rawValue) · \(table.label)") {
                    ForEach(indices(table), id: \.self) { item in
                        Picker("第 \(item) 项" + (table == .balanced && item > 1 ? "（自动逆向计分）" : ""),
                               selection: Binding(get: { values[table]?[item] }, set: { set($0, table: table, item: item) })) {
                            Text("未填").tag(nil as Int?)
                            ForEach(1...5, id: \.self) { n in Text("\(n)").tag(Optional(n)) }
                        }
                    }
                }
            }
            Section {
                Button("计算九种体质转化分") {
                    guard let applicable else { return }
                    result = C.Record(date: Date(), applicableItem: applicable, answers: answers)
                    message = result == nil ? "条目缺失或不一致，请核对原表。" : nil
                }.disabled(applicable == nil || completedCount != 29)
                if let result {
                    ForEach(result.results) { row in
                        VStack(alignment: .leading, spacing: 5) {
                            LabeledContent(row.table.label, value: row.outcome.rawValue)
                            ProgressView(value: row.score, total: 100)
                            Text("原始分 \(row.raw) · 转化分 \(row.score.formatted(.number.precision(.fractionLength(2))))").font(.caption)
                        }
                    }
                    Text("按录入值计算，非医学诊断；可有多个偏颇体质。不根据脉率或脏腑理论补分。").font(.footnote)
                    Button("保存本地计分结果") {
                        do {
                            var current = try read()
                            current.removeAll { $0.id == result.id }; current.append(result)
                            try write(current); message = "结果已保存。"
                        } catch { message = "保存失败，原档案未覆盖。" }
                    }
                }
                if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
            }
            Section("历史结果") {
                ForEach(records.reversed()) { record in
                    DisclosureGroup(record.date.formatted()) {
                        Text(record.version).font(.caption)
                        ForEach(record.results) { row in
                            LabeledContent(row.table.label, value: "\(row.score.formatted(.number.precision(.fractionLength(2)))) · \(row.outcome.rawValue)")
                        }
                        Button("删除记录", role: .destructive) { pendingDelete = record.id }
                    }
                }
            }
        }
        .navigationTitle("国标体质计分")
        .task { do { records = try read() } catch { message = "历史读取失败，不覆盖原记录。" } }
        .confirmationDialog("删除此计分记录？", isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } })) {
            Button("删除", role: .destructive) {
                guard let id = pendingDelete else { return }
                pendingDelete = nil
                do { var current = try read(); current.removeAll { $0.id == id }; try write(current) }
                catch { message = "删除失败，原档案未覆盖。" }
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        }
    }
    private func fileURL() throws -> URL {
        var folder = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("ConstitutionStandardScore", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        return folder.appendingPathComponent("gbt46939-2025.json")
    }
    private func read() throws -> [C.Record] {
        do { return try JSONDecoder().decode([C.Record].self, from: Data(contentsOf: fileURL())) }
        catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError { return [] }
    }
    private func write(_ entries: [C.Record]) throws {
        try JSONEncoder().encode(entries).write(to: fileURL(), options: [.atomic, .completeFileProtection])
        records = entries
    }
}
