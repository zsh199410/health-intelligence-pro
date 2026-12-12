import SwiftUI
import HealthCore

struct PulseKnowledgeView: View {
    @State private var query = ""
    @State private var category: PulseKnowledge.Category?
    private var entries: [PulseKnowledge.Entry] { PulseKnowledge.search(query, category: category) }
    var body: some View {
        List {
            Section {
                Label("脉学学习馆", systemImage: "books.vertical").font(.title2.bold())
                Text("先理解脉位、至数、节律与指下感受，再看相似脉象的区别。教学示意独立于您的真实测量。")
                    .font(.subheadline).foregroundStyle(.secondary)
                Picker("分类", selection: $category) {
                    Text("全部").tag(nil as PulseKnowledge.Category?)
                    ForEach(PulseKnowledge.Category.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                }
            }
            Section("\(entries.count) 种传统术语") {
                if entries.isEmpty { ContentUnavailableView("没有匹配术语", systemImage: "magnifyingglass") }
                ForEach(entries) { entry in
                    NavigationLink { PulseKnowledgeDetailView(entry: entry) } label: {
                        HStack(alignment: .top, spacing: 16) {
                            Text(entry.name).font(.title2.bold()).frame(minWidth: 36)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(entry.category.rawValue).font(.caption).foregroundStyle(.secondary)
                                Text(entry.description).font(.subheadline).foregroundStyle(.primary)
                            }
                        }.padding(.vertical, 8)
                    }.accessibilityIdentifier("pulse-knowledge-" + entry.name)
                }
            }
            Section("体系差异") {
                Text("本目录采用含疾脉的28项检索体系。《濒湖脉学》列27脉；《诊家正眼》增论疾脉。大是描述脉体宽大的补充术语，不与疾互换；不同编排不能宣称统一标准。")
                    .font(.footnote).foregroundStyle(.secondary)
                NavigationLink("大脉 · 补充教学") { PulseLargeTeachingView() }
            }
        }.listStyle(.insetGrouped)
            .navigationTitle("二十八脉")
            .searchable(text: $query, prompt: "搜索脉名或指下特征")
    }
}
struct PulseKnowledgeDetailView: View {
    let entry: PulseKnowledge.Entry
    var body: some View {
        PulseScreen {
            PulsePanel(entry.name + "脉", symbol: "hand.draw") {
                Text(entry.description).font(.title3.weight(.semibold))
                Text("分类依据：" + entry.category.rawValue).font(.subheadline).foregroundStyle(.secondary)
                PulseTeachingAnimationView(name: entry.name)
            }
            PulsePanel("指下特点与鉴别", symbol: "hand.raised") {
                Text(PulseTeaching.profile(entry.name).distinction)
                Text(PulseTeaching.profile(entry.name).comparison).foregroundStyle(.secondary)
            }
            PulsePanel("传感器能看到什么", symbol: "sensor") { Text(PulseTeaching.sensorBoundary(entry.name)).font(.subheadline) }
            PulsePanel("资料来源与边界", symbol: "text.book.closed") {
                Text(PulseTeaching.profile(entry.name).source).font(.footnote)
                Text("经典文字与现代教材的脉名体系、分类和解释有差异；本页不提供病因、脏腑疾病或治疗映射。").font(.footnote).foregroundStyle(.secondary)
                Link("《濒湖脉学》公开古籍文本", destination: URL(string: "https://zh.wikisource.org/wiki/瀕湖脈學")!)
                Link("《诊家正眼》公开古籍文本", destination: URL(string: "https://zh.wikisource.org/wiki/診家正眼")!)
                Link("中国医药信息查询平台 · 二十八脉", destination: URL(string: "https://m.dayi.org.cn/term/800046")!)
            }
        }.navigationTitle(entry.name + "脉")
    }
}
private struct PulseLargeTeachingView: View {
    var body: some View {
        PulseScreen {
            PulsePanel("大脉 · 体系补充", symbol: "books.vertical") {
                PulseTeachingAnimationView(name: "大")
                Text(PulseTeaching.profile("大").distinction)
                Text(PulseTeaching.profile("大").comparison)
                Text("大表示脉体宽大，疾表示至数较急；本页将大作为补充术语教学，不把它冒充《濒湖脉学》的独立条目。")
                Text(PulseTeaching.sensorBoundary("大")).font(.footnote).foregroundStyle(.secondary)
            }
        }.navigationTitle("大脉")
    }
}
