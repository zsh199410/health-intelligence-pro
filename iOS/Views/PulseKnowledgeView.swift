import SwiftUI
import HealthCore

struct PulseKnowledgeView: View {
    @State private var query = ""
    @State private var category: PulseKnowledge.Category?
    private var entries: [PulseKnowledge.Entry] { PulseKnowledge.search(query, category: category) }

    var body: some View {
        List {
            Section("传统理论 · 非测量结果") {
                Text("下列为传统切诊术语的学习摘要。分类为便于检索的编排，并非统一古籍分类。手机 PPG 与 Watch 不具备寸关尺分部、分层按压触诊条件，不能自动判定这些脉象。")
                    .font(.footnote)
                Picker("分类", selection: $category) {
                    Text("全部").tag(nil as PulseKnowledge.Category?)
                    ForEach(PulseKnowledge.Category.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                }
            }
            Section("脉象术语 · \(entries.count) 项") {
                if entries.isEmpty { ContentUnavailableView("没有匹配术语", systemImage: "magnifyingglass") }
                ForEach(entries) { entry in
                    NavigationLink {
                        List {
                            Section("传统指下特征") { Text(entry.description) }
                            Section("分类") { Text(entry.category.rawValue) }
                            Section("辨识局限") {
                                Text("单一触诊特征不能确定病因、脏腑状态或疾病。传统判断需专业切诊及其他信息，不从光学波形自动推断。")
                            }
                        }
                        .navigationTitle(entry.name + "脉")
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(entry.name + "脉").font(.headline)
                            Text(entry.category.rawValue).font(.caption).foregroundStyle(.secondary)
                            Text(entry.description).font(.subheadline)
                        }
                    }
                }
            }
            Section("参考资料") {
                Text("此库采用含疾脉的28项体系。部分资料列大脉而非疾脉；大脉强调指下脉体较大，疾脉强调至数，不能混为一谈。现代检索摘要采用独立表述，不提供疾病映射。")
                    .font(.footnote)
                Link("中国医药信息查询平台 · 二十八脉", destination: URL(string: "https://m.dayi.org.cn/term/800046")!)
                Link("福建省中医药科学院 · 脉诊学习资料", destination: URL(string: "https://fjszyy.com/zhmz_ny.php?classid=6&infoid=1715&yid=632")!)
            }
        }
        .navigationTitle("二十八脉")
        .searchable(text: $query, prompt: "搜索脉名、分类或传统特征")
    }
}
