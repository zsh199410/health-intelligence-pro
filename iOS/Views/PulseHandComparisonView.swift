import SwiftUI
import HealthCore

struct PulseHandComparisonView: View {
    let entries: [PulseArchive.Entry]
    @State private var left: UUID?
    @State private var right: UUID?
    private var a: PulseArchive.Entry? { entries.first { $0.id == left && $0.optical.hand == .left } }
    private var b: PulseArchive.Entry? { entries.first { $0.id == right && $0.optical.hand == .right } }
    var body: some View {
        PulseScreen {
            PulsePanel("选择两次真实测量", symbol: "hands.sparkles") {
                picker("左手", hand: .left, selection: $left)
                picker("右手", hand: .right, selection: $right)
                Text("推荐同一姿势和环境、同样采集模式、先后独立测量。仅使用本人明确标记的记录，不自动给旧档案分配左右。").font(.footnote)
            }
            if let a, let b {
                let l = a.optical, r = b.optical
                if PulseHandComparison.absoluteDifference(left: l, right: r) != nil {
                    PulsePanel("真实波形与周期形态", symbol: "hands.sparkles") { PulseWaveformComparisonView(entries: [a, b]) }
                }
                PulsePanel("原始值与采集条件", symbol: "hands.sparkles") {
                    details(l, title: "左手")
                    details(r, title: "右手")
                    LabeledContent("开始时间间隔", value: (abs(l.start.timeIntervalSince(r.start)) / 60).formatted(.number.precision(.fractionLength(1))) + " 分钟")
                    if let delta = PulseHandComparison.absoluteDifference(left: l, right: r) {
                        LabeledContent("独立脉率绝对差", value: delta.formatted(.number.precision(.fractionLength(1))) + " 次/分")
                        Text("这只是两次独立光学测量的数学差值，不是左右血流量、血压或脏腑差异，也不代表同时测量。").font(.footnote)
                    } else {
                        Text("本次记录不满足对照条件（窗口时长相差超过2秒、开始时间相隔超过10分钟，或时间重叠）；保留原值，不显示差值。").font(.footnote).foregroundStyle(.secondary)
                    }
                    Text("10分钟与2秒为 App 的实验比较条件，不是医学阈值。").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                PulsePanel("独立左右对照", symbol: "hand.raised") { ContentUnavailableView("请选择两侧记录", systemImage: "hand.raised", description: Text("没有标记记录时，请返回测量入口选择相应手。")) }
            }
        }
        .navigationTitle("左右手脉搏对照")
    }
    private func picker(_ label: String, hand: PulseMeasurementSession.MeasurementHand, selection: Binding<UUID?>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.subheadline.weight(.semibold))
        Picker(label, selection: selection) {
            Text("请选择").tag(nil as UUID?)
            ForEach(entries.filter { $0.optical.hand == hand }.prefix(50)) { item in
                Text(item.optical.start.formatted(date: .abbreviated, time: .shortened) + " · " + item.optical.rate.formatted(.number.precision(.fractionLength(0))) + " 次/分").tag(Optional(item.id))
            }
        }.labelsHidden().accessibilityLabel(label)
        }
    }
    private func details(_ o: PulseMeasurementSession.Optical, title: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            LabeledContent(title, value: o.rate.formatted(.number.precision(.fractionLength(1))) + " 次/分")
            Text(o.start.formatted() + " · " + o.end.timeIntervalSince(o.start).formatted(.number.precision(.fractionLength(1))) + " 秒")
            Text("通道 " + o.channel + " · 指尖覆盖 " + o.coverage.formatted(.percent.precision(.fractionLength(1))))
        }.font(.subheadline)
    }
}
