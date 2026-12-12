import SwiftUI
import HealthCore

/// Interaction locates a manual record, not a physical sensor or organ test.
struct PulsePalpationMapView: View {
    @Binding var side: PulseTraditionalRecord.Side
    @Binding var position: PulseTraditionalRecord.Position
    @Binding var depth: PulseTraditionalRecord.Depth
    let recorded: Set<PulseTraditionalRecord.Site>
    @Environment(\.dynamicTypeSize) private var typeSize
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Picker("选择手腕", selection: $side) {
                ForEach(PulseTraditionalRecord.Side.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented)
            Label("拇指侧桡动脉 · 靠手掌为寸，向肘侧为尺", systemImage: "hand.raised")
                .font(.subheadline)
            Text("关部以桡骨茎突附近为传统定位参照；示意不能代替专业人员现场定位。")
                .font(.caption).foregroundStyle(.secondary)
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
            layout {
                ForEach(PulseTraditionalRecord.Position.allCases, id: \.self) { item in
                    Button { position = item } label: {
                        VStack(spacing: 8) {
                            Image(systemName: position == item ? "circle.inset.filled" : "circle")
                            Text(item.rawValue).font(.title3.bold())
                            Text(item == .cun ? "靠近手掌" : item == .guan ? "茎突附近" : "靠近肘侧").font(.caption)
                        }.frame(maxWidth: .infinity).padding(14)
                            .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
                    }.buttonStyle(.plain).foregroundStyle(position == item ? Color.teal : Color.primary)
                        .accessibilityLabel(side.rawValue + item.rawValue)
                        .accessibilityValue(position == item ? "当前选择" : "未选择")
                }
            }
            Text("选择人工观察层次").font(.headline)
            ForEach(PulseTraditionalRecord.Depth.allCases, id: \.self) { layer in
                let site = PulseTraditionalRecord.Site(side: side, position: position, depth: layer)
                Button { depth = layer } label: {
                    HStack(spacing: 12) {
                        Image(systemName: depth == layer ? "checkmark.circle.fill" : "circle")
                        VStack(alignment: .leading, spacing: 4) {
                            Text(layer.rawValue + "取").font(.headline)
                            Text(layer == .superficial ? "轻取层次" : layer == .middle ? "中等按取层次" : "较深按取层次").font(.caption)
                        }
                        Spacer()
                        Text(recorded.contains(site) ? "已记录" : "未记录").font(.caption)
                    }.padding(14).frame(minHeight: 48)
                        .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                }.buttonStyle(.plain).foregroundStyle(depth == layer ? Color.teal : Color.primary)
                    .accessibilityLabel(site.id)
                    .accessibilityValue((recorded.contains(site) ? "已记录" : "未记录") + (depth == layer ? "，当前选择" : ""))
            }
            Text("手机未检测部位、按压深度、力度或脏腑功能；选择仅决定人工记录位置。")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}
