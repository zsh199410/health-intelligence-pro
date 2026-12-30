import SwiftUI
import HealthCore

/// A functional close-up rather than a claim about the physical lens layout.
/// Distinct numbered finger pads make the verified two-finger method explicit.
enum PPGFingertipPlacement: CaseIterable {
    case correct, lensOnly, flashOnly, tilted, pressed, moving
}

struct PPGPhoneBackDiagramView: View {
    var placement: PPGFingertipPlacement = .correct
    var showLabels = true
    var step: Int = 3
    var movement: CGFloat = 0
    private var good: Bool { placement == .correct }
    var body: some View {
        VStack(spacing: 10) {
            if showLabels {
                HStack(spacing: 12) {
                    Label("1 食指 · 主镜头", systemImage: "1.circle.fill").foregroundStyle(.blue)
                    Spacer(minLength: 0)
                    Label("2 中指 · 闪光灯", systemImage: "2.circle.fill").foregroundStyle(.orange)
                }
                .font(.caption.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            }
            GeometryReader { geometry in
                let w = geometry.size.width, h = geometry.size.height
                let left = w * 0.28, right = w * 0.72, y = h * 0.46
                let diameter = min(w * 0.22, h * 0.34)
                ZStack {
                    RoundedRectangle(cornerRadius: 22).fill(Color(uiColor: .secondarySystemBackground))
                    RoundedRectangle(cornerRadius: 22).strokeBorder(.secondary.opacity(0.3))
                    Circle().fill(Color.black.opacity(0.85)).overlay {
                        Circle().strokeBorder(Color.blue, lineWidth: 3)
                    }.frame(width: diameter, height: diameter).position(x: left, y: y)
                    Circle().fill(Color.yellow.opacity(0.85)).overlay {
                        Circle().strokeBorder(Color.orange, lineWidth: 3)
                    }.frame(width: diameter * 0.68, height: diameter * 0.68).position(x: right, y: y)
                    if placement != .flashOnly && (!good || step >= 1) {
                        pad(number: "1", color: .blue, diameter: diameter, pressed: placement == .pressed)
                            .rotationEffect(.degrees(placement == .tilted ? -24 : 0))
                            .position(x: left + (placement == .moving ? diameter * 0.28 : 0),
                                      y: y + (good ? movement : 0))
                    }
                    if placement != .lensOnly && (!good || step >= 2) {
                        pad(number: "2", color: .orange, diameter: diameter, pressed: placement == .pressed)
                            .rotationEffect(.degrees(placement == .tilted ? 24 : 0))
                            .position(x: right, y: y + (good ? movement : 0))
                    }
                    if good && step >= 3 {
                        RoundedRectangle(cornerRadius: 25)
                            .strokeBorder(.green, style: StrokeStyle(lineWidth: 3, dash: [7, 5]))
                            .frame(width: w * 0.92, height: h * 0.83)
                            .position(x: w / 2, y: h / 2)
                    }
                    if placement == .tilted || placement == .lensOnly || placement == .flashOnly {
                        Image(systemName: "sun.max.fill").foregroundStyle(.orange).font(.title2)
                            .position(x: w * 0.89, y: h * 0.13)
                    }
                    if placement == .pressed {
                        Image(systemName: "arrow.down.circle.fill").foregroundStyle(.red).font(.title2)
                            .position(x: w / 2, y: h * 0.16)
                    }
                    if placement == .moving {
                        Image(systemName: "arrow.left.and.right").foregroundStyle(.red).font(.title2)
                            .position(x: w / 2, y: h * 0.18)
                    }
                }
            }
            .frame(height: 158)
            .accessibilityHidden(true)
            if showLabels {
                Text(good && step >= 3 ? "绿色虚线：另一只手遮住周边漏光，勿增加压力" : "功能位置示意 · 不是固定机型的镜头排列")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("双指放置示意：食指盖实际后置主镜头，中指盖闪光灯，轻贴，遮住周边漏光")
    }
    private func pad(number: String, color: Color, diameter: CGFloat, pressed: Bool) -> some View {
        VStack(spacing: 0) {
            ZStack {
                RoundedRectangle(cornerRadius: diameter * 0.48)
                    .fill(Color(red: 0.94, green: 0.76, blue: 0.61))
                RoundedRectangle(cornerRadius: diameter * 0.48)
                    .strokeBorder(color, lineWidth: 3)
                Text(number).font(.title2.bold()).foregroundStyle(.black)
            }
            .frame(width: diameter * 1.22, height: diameter * (pressed ? 0.88 : 1.25))
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(red: 0.94, green: 0.76, blue: 0.61))
                .frame(width: diameter * 0.83, height: diameter * 0.36)
        }
    }
}

struct PPGPlacementAnimationView: View {
    var identifierPrefix = "ppg-guide"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var playing = true
    @State private var selected = 0
    @State private var started = Date()
    private let titles = ["找到部件", "食指盖主镜头", "中指盖闪光灯", "遮光并轻贴静止"]
    private let instructions = [
        "将手机放稳，确认实际使用的后置主镜头和闪光灯。",
        "食指指腹轻盖主镜头，不用指甲，不用力压。",
        "同一只手的中指覆盖闪光灯，两个位置同时盖严。",
        "另一只手遮住周围强光，保持静止；定位成功后会自动开始。"
    ]
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TimelineView(.animation(minimumInterval: 1.0 / 12, paused: !playing || reduceMotion)) { timeline in
                let elapsed = max(0, timeline.date.timeIntervalSince(started))
                let index = playing && !reduceMotion ? Int(elapsed / 2.5) % titles.count : selected
                let phase = elapsed.truncatingRemainder(dividingBy: 2.5)
                let offset: CGFloat = playing && !reduceMotion && (index == 1 || index == 2) ? CGFloat(max(0, 1 - phase / 0.6)) * -24 : 0
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("步骤 \(index + 1)/4").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer()
                        Text(titles[index]).font(.headline)
                    }
                    PPGPhoneBackDiagramView(step: index, movement: offset)
                    Text(instructions[index]).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    ProgressView(value: Double(index + 1), total: 4)
                }
                .accessibilityIdentifier(identifierPrefix + "-step")
            }
            HStack {
                if !reduceMotion {
                    Button {
                        playing.toggle()
                        selected = 0
                        started = Date()
                    } label: {
                        Label(playing ? "暂停动画" : "播放动画", systemImage: playing ? "pause.circle" : "play.circle")
                    }.buttonStyle(.bordered).accessibilityIdentifier(identifierPrefix + "-play")
                }
                Spacer()
                Button {
                    playing = false; selected = (selected + 1) % titles.count
                } label: { Label("下一步", systemImage: "arrow.right.circle") }
                    .buttonStyle(.bordered).accessibilityIdentifier(identifierPrefix + "-next")
            }
            if reduceMotion { Text("已遵循系统减少动态效果设置，可手动切换步骤。").font(.caption).foregroundStyle(.secondary) }
        }
        .onAppear { started = Date(); if reduceMotion { playing = false } }
    }
}

struct PPGCaptureGuideView: View {
    var precision = false
    var body: some View {
        List {
            Section("四步动画演示") { PPGPlacementAnimationView() }
            Section("正确动作") {
                Label("食指盖主镜头，中指盖闪光灯", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                Label("另一只手从周边遮光，别压测量手指", systemImage: "hand.raised")
                Label("手机放稳，前臂有支撑，轻贴且不动", systemImage: "checkmark.circle")
                Text(precision ? "每轮约30秒，轮间休息至少15秒，同一只手完成三轮。" : "定位完成后自动开始，采集约12秒；无需一直用力。")
                Text("不同机型的镜头与闪光灯位置不同；图中是功能示意，请以实际主镜头为准。").font(.footnote).foregroundStyle(.secondary)
            }
            Section("常见错误与改正") {
                wrong(.lensOnly, "只盖镜头", "中指补盖闪光灯，两处同时盖严。")
                wrong(.flashOnly, "只盖闪光灯", "食指补盖实际使用的主镜头。")
                wrong(.tilted, "边缘漏光", "轻贴，另一只手遮住周边强光。")
                wrong(.pressed, "按得过重", "放松压力，不要压到指腹发白或不适。")
                wrong(.moving, "采集中移动", "前臂与手机放稳；失败后按提示重测。")
            }
            Section("左右手如何选择") {
                Text("日常选择舒适且容易覆盖的一侧。连续趋势尽量固定同一侧、同样姿势；精准三轮中不要换手。想对照双手时分别测量并标记，不能由差值诊断脏腑或血管病。")
                Text("测量的是覆盖主镜头的食指脉搏信号，不是手腕寸关尺切诊。").font(.footnote).foregroundStyle(.secondary)
            }
            Section("定位引导分级") {
                ForEach(PulsePlacementTier.allCases, id: \.rawValue) { tier in
                    VStack(alignment: .leading, spacing: 4) {
                        Label("\(tier.rawValue + 1). \(tier.title)",
                              systemImage: tier == .ready ? "checkmark.circle.fill" : "circle.dashed")
                            .font(.headline)
                            .foregroundStyle(tier == .ready ? .green : .primary)
                        Text(tier.instruction).font(.subheadline)
                        Text(tier.nextStepText).font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
                Text("采集时页面会按当前信号提示所处级别；级别只说明放置状态，不代表脉象强弱。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .accessibilityIdentifier("ppg-guide-tier-list")
            Section("失败自助排查") {
                ForEach(PulseFailureCategory.allCases, id: \.rawValue) { category in
                    troubleshootGroup(category)
                }
                Text("连续同类失败 3 次以上，先按清单逐项确认或休息片刻，不要原样反复重测；原因未明不等于身体异常。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .accessibilityIdentifier("ppg-guide-troubleshoot")
            Section("何时停止") {
                Label("手指发热、疼痛或明显不适，立即停止并移开手指。", systemImage: "exclamationmark.triangle")
                Text("定位超时、相机中断或质量不通过时，本次不生成有效脉率。")
            }
        }
        .listStyle(.insetGrouped)
    }

    /// 每类取一个代表拒测码展示其排查清单，与失败后提示同源。
    private func troubleshootGroup(_ category: PulseFailureCategory) -> some View {
        let code: String
        switch category {
        case .placement: code = "C-COVERAGE"
        case .light: code = "E-CHANNEL-CONFLICT"
        case .stability: code = "E-PEAKS"
        case .duration: code = "P-DURATION"
        case .device: code = "S-NO-FRAMES"
        case .unknown: code = ""
        }
        let checklist = PulseTroubleshooting.checklist(forRejectCode: code)
        return VStack(alignment: .leading, spacing: 6) {
            Label(category.rawValue, systemImage: "checklist").font(.headline)
            Text(checklist.headline).font(.subheadline).foregroundStyle(.secondary)
            ForEach(Array(checklist.items.enumerated()), id: \.offset) { index, item in
                Text("\(index + 1). \(item.title)：\(item.detail)")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(checklist.retryAdvice).font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private func wrong(_ placement: PPGFingertipPlacement, _ title: String, _ correction: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: "xmark.circle.fill").font(.headline).foregroundStyle(.red)
            PPGPhoneBackDiagramView(placement: placement, showLabels: false)
            Text(correction).font(.subheadline)
        }
        .padding(.vertical, 4)
    }
}


/// Correction guidance uses existing capture reasons, not inferred diagnoses.
struct PPGCorrectionGuide {
    let title: String
    let instruction: String
    let placement: PPGFingertipPlacement?
    static func forRejection(_ code: String?, message: String) -> Self? {
        if message.contains("温度") || message.contains("发热") {
            return .init(title: "先降温", instruction: "移开手指，等待手机和手指恢复舒适后再测。", placement: nil)
        }
        if message.contains("中断") || message.contains("权限") {
            return .init(title: "重新准备", instruction: "检查相机可用性和权限，回到前台后重试。", placement: nil)
        }
        switch code {
        case "E-CHANNEL-CONFLICT":
            return .init(title: "遮光后重测", instruction: "几个颜色通道检出的脉率不一致：另一只手遮住镜头周围、轻贴勿压、保持静止后重测。", placement: .tilted)
        case "S-NO-FRAMES", "S-CLOCK", "Q-INV", "E-QUALITY":
            return .init(title: "重新准备相机", instruction: "关闭其他正在使用相机的 App，回到前台后重新测量。", placement: nil)
        case "S-LIGHT-LIMIT":
            return .init(title: "休息后再测", instruction: "补光已达安全时限，移开手指休息一下再测。", placement: nil)
        case "Q-CLIP", "C-COVERAGE", "Q-CONTACT":
            return .init(title: "检查覆盖与漏光", instruction: "两根手指分别盖严主镜头和闪光灯，轻贴，另一只手遮光。", placement: .tilted)
        case "Q-TIME", "E-SEGMENT", "E-INTERVALS", "E-PEAKS":
            return .init(title: "重新稳定采集", instruction: "放稳手机和手臂，不换手，不移动；测量失败也可能有其他原因。", placement: .moving)
        case "Q-FLAT", "E-SWING":
            return .init(title: "检查指腹接触", instruction: "放松压力，确认食指盖的是实际主镜头。信号偏弱并不等于脉弱。", placement: .pressed)
        case "P-DURATION", "Q-DUR":
            return .init(title: "采集时长不足", instruction: "定位成功后保持静止直到自动结束，不要提前移开。", placement: .moving)
        default:
            if message.contains("盖严") || message.contains("位置") {
                return .init(title: "重新放置双指", instruction: "食指盖主镜头、中指盖闪光灯，两处同时轻盖。", placement: .lensOnly)
            }
            return nil
        }
    }
}
