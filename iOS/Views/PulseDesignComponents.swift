import SwiftUI
import Charts
import HealthCore

struct PulsePanel<Content: View>: View {
    let title: String
    let symbol: String
    let content: Content
    init(_ title: String, symbol: String, @ViewBuilder content: () -> Content) {
        self.title = title; self.symbol = symbol; self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(title, systemImage: symbol).font(.headline).foregroundStyle(.primary).accessibilityAddTraits(.isHeader)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: HealthTheme.cardRadius, style: .continuous))
    }
}
struct PulseScreen<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) { content }
                .padding(HealthTheme.pageMargin).frame(maxWidth: 760)
                .safeAreaPadding(.bottom, HealthTheme.tabBarClearance)
                .frame(maxWidth: .infinity)
        }.background(Color(uiColor: .systemGroupedBackground))
    }
}
struct ConstitutionResultCard: View {
    let record: ConstitutionStandardScore.Record
    @State private var selectedType: String?
    @ScaledMetric(relativeTo: .body) private var chartHeight = 310.0
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            let confirmed = ConstitutionGuidance.confirmed(record)
            let tendencies = ConstitutionGuidance.tendencies(record)
            Text(confirmed.isEmpty ? (tendencies.isEmpty ? "未达到判定阈值" : "存在倾向性体质") : confirmed.map(\.table.label).joined(separator: "、"))
                .font(.title2.bold()).fixedSize(horizontal: false, vertical: true)
            if confirmed.count > 1 { Text("多种体质兼夹：全部保留，不强行选出单一主体质。").font(.subheadline) }
            if !tendencies.isEmpty { Text("倾向：" + tendencies.map(\.table.label).joined(separator: "、")).font(.subheadline).foregroundStyle(.secondary) }
            Chart(record.results) { row in
                BarMark(x: .value("转化分", row.score), y: .value("体质", row.table.label))
                    .foregroundStyle(Color.teal)
                    .accessibilityLabel(row.table.label)
                    .accessibilityValue("\(row.score.formatted(.number.precision(.fractionLength(1)))) 分，\(row.outcome.rawValue)")
            }
            .chartYSelection(value: $selectedType)
            .chartXScale(domain: 0...100)
            .chartXAxisLabel("转化分 / 100")
            .frame(height: min(chartHeight, 600))
            .accessibilityLabel("九类体质转化分，完整数值与判定见下方")
            Text("查看体质解释").font(.subheadline.weight(.semibold))
            Picker("查看体质解释", selection: $selectedType) {
                Text("请选择").tag(nil as String?)
                ForEach(record.results) { row in Text(row.table.label).tag(Optional(row.table.label)) }
            }
            if let row = record.results.first(where: { $0.table.label == selectedType }) {
                let content = ConstitutionGuidance.content(row.table)
                Text(row.table.label + "：" + row.score.formatted(.number.precision(.fractionLength(1))) + " 分 · " + row.outcome.rawValue).font(.headline)
                Text(content.characteristics).font(.subheadline)
                Text("条目解释不代表您符合此体质，判定以实际分数和标准条件为准。").font(.caption).foregroundStyle(.secondary)
            }
            DisclosureGroup("九类分数与判定依据") {
                ForEach(record.results) { row in
                    LabeledContent(row.table.label, value: "\(row.score.formatted(.number.precision(.fractionLength(1)))) · \(row.outcome.rawValue)")
                }
                Text("偏颇质：≥40为是，30至不足40为倾向；平和质需≥60且其他八类分别低于30或40。转化分不是患病概率。").font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(confirmed + tendencies) { row in
                let text = ConstitutionGuidance.content(row.table)
                VStack(alignment: .leading, spacing: 8) {
                    Text(row.table.label + " · " + row.outcome.rawValue).font(.headline)
                    Text(text.characteristics)
                    Label(text.daily, systemImage: "leaf").font(.subheadline)
                    Text("继续观察：" + text.observe).font(.footnote).foregroundStyle(.secondary)
                }.padding(.vertical, 4)
            }
            Text("来源：本人问卷 · " + record.date.formatted() + " · " + record.version)
                .font(.caption).foregroundStyle(.secondary)
            DisclosureGroup("一般生活建议参考资料") {
                Link("WHO · 身体活动与久坐指南", destination: URL(string: "https://www.who.int/publications/i/item/9789240015128")!)
                Link("中国营养学会 · 中国居民膳食指南", destination: URL(string: "https://dg.cnsoc.org/")!)
                Text("这些资料支持一般生活方式原则，不证明按某体质采取干预具有个体疗效。").font(.caption).foregroundStyle(.secondary)
            }
            Text("生活建议为一般健康教育，独立于标准计分条文；不替代个体医疗或营养建议。")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
