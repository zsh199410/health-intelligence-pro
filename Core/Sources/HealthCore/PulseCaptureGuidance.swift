import Foundation

/// Build 80 线A：把脉采集体验深化纯逻辑。
/// 定位引导分级只把采集服务已有的实时信号翻译成有序文案，
/// 阈值与 PPGCameraCapture 现有 hint 口径一致（接触比 0.5、
/// 偏暗 0.3、过曝 0.85、空间对比 0.04），不改变任何质量门禁，
/// 也不据此判断脉象强弱。失败排查清单按既有拒测码给出
/// 自助检查顺序；查不出原因时如实说可能有其他原因，不编造。

/// 定位阶段的一组实时信号（与采集服务 tick 里计算的量同口径）。
public struct PulsePlacementSignals: Equatable {
    /// 近期帧中通过指尖接触启发式的比例 0...1。
    public var contactRatio: Double
    /// 近期帧红通道均值 0...1。
    public var meanRed: Double
    /// 近期帧削波比例均值 0...1。
    public var meanClippedFraction: Double
    /// 是否疑似环境光漏入（PulseAmbientQuality 口径）。
    public var ambientLeakSuspected: Bool
    /// 空间对比：左减右、上减下（正值表示左侧/上方更亮）。
    public var contrastX: Double
    public var contrastY: Double
    /// 是否已进入稳定覆盖（coveredSince 非空）。
    public var stableCovered: Bool

    public init(contactRatio: Double = 0, meanRed: Double = 0,
                meanClippedFraction: Double = 0,
                ambientLeakSuspected: Bool = false,
                contrastX: Double = 0, contrastY: Double = 0,
                stableCovered: Bool = false) {
        self.contactRatio = contactRatio
        self.meanRed = meanRed
        self.meanClippedFraction = meanClippedFraction
        self.ambientLeakSuspected = ambientLeakSuspected
        self.contrastX = contrastX
        self.contrastY = contrastY
        self.stableCovered = stableCovered
    }
}

/// 定位引导分级：级别越高离可采集越近。文案只指导放置动作。
public enum PulsePlacementTier: Int, CaseIterable, Equatable {
    case notPlaced = 0      // 还没盖上
    case partialCover = 1   // 盖了一部分
    case leaking = 2        // 漏光（环境光或一侧没盖严）
    case tooDark = 3        // 偏暗（压太重或补光未稳）
    case overexposed = 4    // 过曝（补光过强/削波）
    case ready = 5          // 位置良好

    public var title: String {
        switch self {
        case .notPlaced: return "还没盖上"
        case .partialCover: return "盖了一部分"
        case .leaking: return "有漏光"
        case .tooDark: return "信号偏暗"
        case .overexposed: return "信号过曝"
        case .ready: return "位置良好"
        }
    }

    public var instruction: String {
        switch self {
        case .notPlaced:
            return "食指指腹盖主镜头、中指盖闪光灯，两处同时轻盖。"
        case .partialCover:
            return "指腹完全覆盖镜头和闪光灯，轻贴勿压，不要用指甲。"
        case .leaking:
            return "另一只手遮住镜头周围，或到暗一点的地方；漏光一侧再盖严一点。"
        case .tooDark:
            return "手指轻一点，别用力压；补光正在增强，稍等它稳定。"
        case .overexposed:
            return "保持轻贴别动，补光会自动下调；不要把手指抬起来。"
        case .ready:
            return "保持静止，马上自动开始；采集中不要换手或移动。"
        }
    }

    /// 这一级离自动开始还差什么，供引导页逐级展示。
    public var nextStepText: String {
        switch self {
        case .notPlaced: return "先把两根手指都放到位。"
        case .partialCover: return "盖严后看是否漏光。"
        case .leaking: return "遮光后等信号稳定。"
        case .tooDark: return "放松压力，等补光稳定。"
        case .overexposed: return "等补光下调到稳定。"
        case .ready: return "已可采集，保持静止即可。"
        }
    }
}

public enum PulsePlacementGuidance {
    /// 与采集服务现有 hint 相同的判定顺序与阈值，只做分级翻译。
    public static func tier(for signals: PulsePlacementSignals) -> PulsePlacementTier {
        if signals.stableCovered { return .ready }
        if signals.ambientLeakSuspected { return .leaking }
        if abs(signals.contrastX) > 0.04 || abs(signals.contrastY) > 0.04 {
            return .leaking
        }
        if signals.contactRatio < 0.1 { return .notPlaced }
        if signals.contactRatio < 0.5 { return .partialCover }
        if signals.meanRed > 0.85 || signals.meanClippedFraction > 0.1 {
            return .overexposed
        }
        if signals.meanRed < 0.3 { return .tooDark }
        return .ready
    }

    /// 漏光方向提示：更亮的一侧需要盖严。无明显方向返回 nil。
    public static func leakDirectionText(for signals: PulsePlacementSignals) -> String? {
        var moves: [String] = []
        if signals.contrastX > 0.04 { moves.append("向左移一点") }
        if signals.contrastX < -0.04 { moves.append("向右移一点") }
        if signals.contrastY > 0.04 { moves.append("向上移一点") }
        if signals.contrastY < -0.04 { moves.append("向下移一点") }
        guard !moves.isEmpty else { return nil }
        return moves.joined(separator: "，") + "，盖严漏光的一侧。"
    }

    /// 一行实时引导：分级标题 + 动作；漏光时附方向。
    public static func liveText(for signals: PulsePlacementSignals) -> String {
        let tier = tier(for: signals)
        if tier == .leaking, let direction = leakDirectionText(for: signals) {
            return "\(tier.title)：\(direction)"
        }
        return "\(tier.title)：\(tier.instruction)"
    }
}

/// 失败排查的归类，只用于组织清单，不作医学解释。
public enum PulseFailureCategory: String, CaseIterable, Equatable {
    case placement = "位置覆盖"
    case light = "光线补光"
    case stability = "稳定静止"
    case duration = "采集时长"
    case device = "相机设备"
    case unknown = "原因未明"
}

public struct PulseTroubleshootItem: Equatable {
    public let title: String
    public let detail: String
    public init(title: String, detail: String) {
        self.title = title
        self.detail = detail
    }
}

/// 一次拒测的自助排查清单：按顺序逐项检查，查完再重测。
public struct PulseTroubleshootChecklist: Equatable {
    public let category: PulseFailureCategory
    public let headline: String
    public let items: [PulseTroubleshootItem]
    /// 重测时机：立即 / 休息后 / 先处理设备问题。
    public let retryAdvice: String

    public var summaryText: String {
        "\(category.rawValue)：\(headline)（共 \(items.count) 项检查）"
    }
}

public enum PulseTroubleshooting {
    /// 按既有拒测码给清单；未知码给通用清单并明示原因未明。
    public static func checklist(forRejectCode code: String?) -> PulseTroubleshootChecklist {
        switch code {
        case "Q-CLIP", "C-COVERAGE", "Q-CONTACT":
            return PulseTroubleshootChecklist(
                category: .placement,
                headline: "覆盖不稳或削波过多，先查双指位置",
                items: [
                    item("两处同时盖严", "食指盖实际使用的主镜头，中指盖闪光灯，缺一不可。"),
                    item("指腹轻贴", "不用指甲，不压到指腹发白；压力大反而信号差。"),
                    item("周边遮光", "另一只手遮住镜头周围，强光下换到暗一点的地方。"),
                    item("保持到结束", "定位成功后不要抬手指、不要换手，直到自动结束。")
                ],
                retryAdvice: "逐项确认后可立即重测。")
        case "E-CHANNEL-CONFLICT":
            return PulseTroubleshootChecklist(
                category: .light,
                headline: "几个颜色通道检出的脉率不一致，多为漏光干扰",
                items: [
                    item("遮住周边漏光", "另一只手从周边遮光，别压测量手指。"),
                    item("轻贴勿压", "放松压力，确认食指盖的是实际主镜头。"),
                    item("环境变暗", "关掉正对镜头的强光，或换到暗一点的位置。"),
                    item("全程静止", "手臂有支撑，手机放稳，采集中不移动。")
                ],
                retryAdvice: "遮光后可立即重测；反复出现先休息再测。")
        case "Q-FLAT", "E-SWING":
            return PulseTroubleshootChecklist(
                category: .placement,
                headline: "信号变化太弱，先查指腹接触",
                items: [
                    item("确认主镜头", "食指盖的必须是实际工作的后置主镜头，不是其他镜头。"),
                    item("放松压力", "轻贴即可，压太重会把血流信号压没。"),
                    item("手指温度", "手指太凉时先搓热再测；信号偏弱不等于脉弱。"),
                    item("盖严闪光灯", "中指同时盖严闪光灯，补光才能进指腹。")
                ],
                retryAdvice: "调整接触后可立即重测。")
        case "Q-TIME", "E-SEGMENT", "E-INTERVALS", "E-PEAKS", "E-QUALITY":
            return PulseTroubleshootChecklist(
                category: .stability,
                headline: "没提取到足够稳定的脉搏间期，先查静止与支撑",
                items: [
                    item("手机与手臂放稳", "前臂有支撑，手机不晃，手指不滑动。"),
                    item("不换手不说话", "采集中不换手、不移动，呼吸保持平稳。"),
                    item("遮光轻贴", "漏光和重压都会破坏间期稳定性，一并检查。"),
                    item("休息片刻", "刚运动完或心跳很快时，先静坐一分钟再测。")
                ],
                retryAdvice: "静坐片刻后重测；测量失败也可能有其他原因。")
        case "P-DURATION", "Q-DUR":
            return PulseTroubleshootChecklist(
                category: .duration,
                headline: "有效采集时长不足",
                items: [
                    item("等自动结束", "定位成功后保持静止直到自动结束，不要提前移开。"),
                    item("精准三轮同手", "精准模式每轮约30秒、轮间休息至少15秒，同一只手完成。"),
                    item("别中途抬指", "中途抬起会让有效时长重新计算。")
                ],
                retryAdvice: "可立即重测，注意等它自己结束。")
        case "S-LIGHT-LIMIT":
            return PulseTroubleshootChecklist(
                category: .light,
                headline: "补光已达安全时限",
                items: [
                    item("移开手指休息", "等手机和手指恢复舒适后再测。"),
                    item("检查发热", "手指发热、疼痛或明显不适时不要继续测。")
                ],
                retryAdvice: "休息后再测，不要连续硬测。")
        case "S-NO-FRAMES", "S-CLOCK", "Q-INV":
            return PulseTroubleshootChecklist(
                category: .device,
                headline: "相机画面或时钟异常，先查设备状态",
                items: [
                    item("关闭占用相机的 App", "其他正在使用相机的 App 先关掉。"),
                    item("回到前台重试", "切回本 App 前台，等待相机重新准备。"),
                    item("检查权限", "确认已允许相机权限；补光灯过热保护时稍等几秒。"),
                    item("仍不行就重启 App", "完全退出后重新打开再测。")
                ],
                retryAdvice: "处理完设备问题后再测。")
        default:
            return PulseTroubleshootChecklist(
                category: .unknown,
                headline: "这次没有生成有效脉率，原因未明",
                items: [
                    item("双指盖严", "食指盖主镜头、中指盖闪光灯，轻贴勿压。"),
                    item("遮光静止", "另一只手遮光，手臂与手机放稳，全程不移动。"),
                    item("等自动结束", "不要提前移开手指。"),
                    item("仍失败先停", "连续失败时先休息，不要靠降低质量要求换结果。")
                ],
                retryAdvice: "按通用清单检查后重测；原因未明不等于身体异常。")
        }
    }

    /// 连续失败升级提示：同类拒测累计达到 3 次时，建议停下来
    /// 按清单逐项排查或休息，而不是原样反复重测。不足返回 nil。
    public static func escalationText(recentRejectCodes: [String]) -> String? {
        guard recentRejectCodes.count >= 3 else { return nil }
        var counts: [PulseFailureCategory: Int] = [:]
        for code in recentRejectCodes {
            counts[checklist(forRejectCode: code).category, default: 0] += 1
        }
        guard let top = counts.max(by: { $0.value < $1.value }),
              top.value >= 3 else { return nil }
        return "最近已有 \(top.value) 次同类失败（\(top.key.rawValue)）：先按排查清单逐项确认，或休息片刻再测，不要原样反复重测。"
    }

    private static func item(_ title: String, _ detail: String) -> PulseTroubleshootItem {
        PulseTroubleshootItem(title: title, detail: detail)
    }
}
