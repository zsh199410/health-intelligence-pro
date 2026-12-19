import Foundation

/// Detailed result + everyday care plan derived from the pulse tendency
/// inference and the same measured values. Wellness reference only:
/// not a diagnosis, not treatment, no medication or prescription advice.
/// Every state item traces back to a measured value; missing inputs are
/// named, never invented.
public enum PulseCarePlan {
    public struct Inputs: Equatable, Sendable {
        public var primaryTendency: String?
        public var secondaryTendency: String?
        public var confidenceText: String?
        public var reasonCount: Int
        public var questionnaireDone: Bool
        public var historyCount: Int
        public var rate: Double?
        public var intervalCV: Double?
        public var restingHeartRate: Double?
        public var hrvSDNN: Double?
        public var respiratoryRate: Double?
        public var oxygenSaturation: Double?
        public var sleepHours: Double?
        public var steps: Double?
        /// Signal-quality inputs for graded presentation. Nil/0 means
        /// not supplied (older callers); never treated as good quality.
        public var coverage: Double?
        public var roundSpread: Double?
        public var roundCount: Int

        public init(primaryTendency: String? = nil, secondaryTendency: String? = nil,
                    confidenceText: String? = nil, reasonCount: Int = 0,
                    questionnaireDone: Bool = false, historyCount: Int = 0,
                    rate: Double? = nil, intervalCV: Double? = nil,
                    restingHeartRate: Double? = nil, hrvSDNN: Double? = nil,
                    respiratoryRate: Double? = nil, oxygenSaturation: Double? = nil,
                    sleepHours: Double? = nil, steps: Double? = nil,
                    coverage: Double? = nil, roundSpread: Double? = nil,
                    roundCount: Int = 0) {
            self.primaryTendency = primaryTendency
            self.secondaryTendency = secondaryTendency
            self.confidenceText = confidenceText
            self.reasonCount = reasonCount
            self.questionnaireDone = questionnaireDone
            self.historyCount = historyCount
            self.rate = rate
            self.intervalCV = intervalCV
            self.restingHeartRate = restingHeartRate
            self.hrvSDNN = hrvSDNN
            self.respiratoryRate = respiratoryRate
            self.oxygenSaturation = oxygenSaturation
            self.sleepHours = sleepHours
            self.steps = steps
            self.coverage = coverage
            self.roundSpread = roundSpread
            self.roundCount = roundCount
        }
    }

    public struct Section: Identifiable, Equatable, Sendable {
        public let title: String
        public let items: [String]
        public var id: String { title }
        public init(title: String, items: [String]) {
            self.title = title
            self.items = items
        }
    }

    public struct Result: Equatable, Sendable {
        public let stateItems: [String]
        public let careSections: [Section]
        public let retestItems: [String]
        public let redFlagItems: [String]
        public let accuracyItems: [String]
        /// Signal-quality tier + how to read the plan at that tier.
        public let qualityLines: [String]
        public var textLines: [String] {
            var lines = ["详细结果与保养方案（养生参考，非诊断非治疗，不含用药建议）"]
            lines += qualityLines.map { "· " + $0 }
            lines.append("身体状态逐项：")
            lines += stateItems.map { "· " + $0 }
            for section in careSections {
                lines.append(section.title + "：")
                lines += section.items.map { "· " + $0 }
            }
            lines.append("复测建议：")
            lines += retestItems.map { "· " + $0 }
            if !accuracyItems.isEmpty {
                lines.append("让结果更准：")
                lines += accuracyItems.map { "· " + $0 }
            }
            lines.append("就医提醒：")
            lines += redFlagItems.map { "· " + $0 }
            return lines
        }
    }

    private static func num(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 1
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    public static func generate(_ inputs: Inputs) -> Result {
        // Older callers do not supply roundCount; a present rate then
        // counts as one round, never as repeatability evidence.
        let effectiveRounds = inputs.roundCount > 0 ? inputs.roundCount
            : (inputs.rate == nil ? 0 : 1)
        let tier = PulseReportQuality.tier(
            roundCount: effectiveRounds, spread: inputs.roundSpread,
            intervalCV: inputs.intervalCV, coverage: inputs.coverage)
        return Result(stateItems: stateItems(inputs),
               careSections: careSections(primary: inputs.primaryTendency, inputs: inputs),
               retestItems: retestItems(inputs, tier: tier),
               redFlagItems: redFlags,
               accuracyItems: accuracyItems(inputs, tier: tier),
               qualityLines: [tier.rawValue + "。",
                              PulseReportQuality.carePresentationLine(tier)])
    }

    private static func stateItems(_ inputs: Inputs) -> [String] {
        var items: [String] = []
        if let primary = inputs.primaryTendency {
            var line = "体质倾向推测以" + primary + "为主"
            if let secondary = inputs.secondaryTendency {
                line += "、" + secondary + "为次"
            }
            line += "，依据 " + String(inputs.reasonCount) + " 条实测理由。"
            items.append(line)
        } else {
            items.append("本次没有有效脉率，暂不推测体质倾向；遮光、两指盖严后重测。")
        }
        if let rate = inputs.rate {
            if rate > 92 {
                items.append("本次脉率 " + num(rate) + " 次/分，偏快；刚活动、紧张、咖啡因、睡眠不足都会让脉率变快，安静休息几分钟后复测更可比。")
            } else if rate < 58 {
                items.append("本次脉率 " + num(rate) + " 次/分，偏慢；常运动的人静息偏慢可以是常见现象，若伴头晕乏力要重视下面的就医提醒。")
            } else {
                items.append("本次脉率 " + num(rate) + " 次/分，在常见静息区间。")
            }
        }
        if let cv = inputs.intervalCV {
            if cv > 0.09 {
                items.append("峰间距波动较大（变异 " + num(cv * 100) + "%），可能与手指移动、压力变化有关，也建议安静状态下复测确认节律。")
            } else {
                items.append("节律较规整（峰间距变异 " + num(cv * 100) + "%）。")
            }
        }
        if let resting = inputs.restingHeartRate {
            items.append("手表静息心率 " + num(resting) + " 次/分，和自己近 30 天的水平比更有意义，单次高低说明不了问题。")
        }
        if let hrv = inputs.hrvSDNN {
            if hrv < 25 {
                items.append("手表 HRV（SDNN）" + num(hrv) + " 毫秒，偏低时常见于没睡好、压力大或身体疲劳，先把睡眠和休息补回来再看趋势。")
            } else {
                items.append("手表 HRV（SDNN）" + num(hrv) + " 毫秒，看长期趋势比看单次更可靠。")
            }
        }
        if let sleep = inputs.sleepHours {
            if sleep < 6.5 {
                items.append("最近睡眠约 " + num(sleep) + " 小时，明显偏少；睡眠不足会同时影响脉率、HRV 和体质推测，先补觉再复测。")
            } else if sleep < 7 {
                items.append("最近睡眠约 " + num(sleep) + " 小时，略少，尽量睡满 7 小时以上。")
            } else {
                items.append("最近睡眠约 " + num(sleep) + " 小时，时长基本够，规律作息继续保持。")
            }
        }
        if let oxygen = inputs.oxygenSaturation {
            if oxygen < 94 {
                items.append("手表血氧 " + num(oxygen) + "%，偏低；手表血氧受佩戴和温度影响，先戴紧、暖手后复测，持续偏低或伴气短要就医。")
            } else {
                items.append("手表血氧 " + num(oxygen) + "%，在常见区间。")
            }
        }
        if let respiratory = inputs.respiratoryRate {
            if respiratory > 20 {
                items.append("呼吸频率 " + num(respiratory) + " 次/分，偏快；紧张、活动后、发热时都会变快，安静时仍快要留意。")
            } else {
                items.append("呼吸频率 " + num(respiratory) + " 次/分。")
            }
        }
        if let steps = inputs.steps {
            if steps < 4000 {
                items.append("今日步数约 " + num(steps) + " 步，活动偏少，久坐后起身走动对循环和睡眠都有帮助。")
            } else {
                items.append("今日步数约 " + num(steps) + " 步。")
            }
        }
        if items.count <= 1 {
            items.append("手表数据较少，本次主要依据脉象；戴手表同步睡眠、心率后再测，逐项说明会更完整。")
        }
        return items
    }

    private static func careSections(primary: String?, inputs: Inputs) -> [Section] {
        let plan: (sleep: [String], food: [String], move: [String], mood: [String])
        switch primary {
        case "气虚质":
            plan = (["早睡不熬夜，午间小憩 20 分钟左右，别睡太久。",
                     "说话做事留三分力，累了就歇，不硬撑。"],
                    ["多吃山药、小米、红枣、鸡肉、牛肉等补气健脾的食物，七分饱。",
                     "少吃生冷、油腻和过甜的，吃饭细嚼慢咽。"],
                    ["选散步、八段锦、太极这类缓和运动，微微出汗就好，不大汗淋漓。",
                     "每天活动分几次完成，比一次练到累更合适。"],
                    ["少操心少纠结，事情一件件来；睡前放下手机，让脑子先休息。"])
        case "阳虚质":
            plan = (["早睡晚起顺应天时，睡前泡脚 15 分钟左右，水温以舒适为准。",
                     "空调房和冬天注意腰腹、脚踝保暖，不贪凉。"],
                    ["多吃羊肉、韭菜、生姜、桂圆等温性食物，趁热吃。",
                     "少吃冷饮、凉菜和寒性水果，喝温水。"],
                    ["白天多晒太阳，散步、慢跑到身体发热微微出汗。",
                     "避免清晨和夜里在冷风里剧烈运动。"],
                    ["多和人聊天活动，少一个人闷着；情绪低落时先动起来再想事情。"])
        case "阴虚质":
            plan = (["尽量 23 点前睡，熬夜最伤阴；睡前少刷手机。",
                     "午休短一点，晚上睡前温水泡脚帮助入睡。"],
                    ["多吃银耳、百合、梨、鸭肉、黑芝麻等滋阴润燥的食物，多喝水。",
                     "忌辛辣、烧烤、烈酒，少吃羊肉等燥热食物。"],
                    ["选瑜伽、散步、游泳等不剧烈的运动，避免大汗伤津。",
                     "运动后及时补水，不在高温时段硬练。"],
                    ["少生气少较劲，心烦时深呼吸、听舒缓音乐，把火气降下来。"])
        case "痰湿质":
            plan = (["不熬夜、不贪睡，起床后开窗通风，让身体醒过来。",
                     "晚饭别太晚太饱，睡前三小时尽量不吃东西。"],
                    ["饮食清淡，多吃冬瓜、薏米、赤小豆、白萝卜，少油少甜少酒。",
                     "少吃肥肉、奶油、甜饮料，吃饭七分饱。"],
                    ["这是最需要多动的类型：快走、骑车、球类，逐步做到每天出汗。",
                     "久坐每一小时起身活动几分钟。"],
                    ["多参加集体活动，少宅着；情绪闷时用运动排解，不用吃东西排解。"])
        case "湿热质":
            plan = (["不熬夜，熬夜助湿热；保持居住环境干爽通风。",
                     "出汗后及时擦干换衣，不穿潮湿衣服久坐。"],
                    ["多吃绿豆、冬瓜、苦瓜、薏米等清热利湿的食物，多喝水。",
                     "忌辛辣、油炸、烧烤和酒，少吃榴莲、荔枝等热性水果。"],
                    ["选游泳、快走等出汗多的运动，把湿热排出去。",
                     "运动后补水，不马上冲冷水澡。"],
                    ["少生闷气，心烦意乱时先散步降温，再处理事情。"])
        case "血瘀质":
            plan = (["作息规律不熬夜，睡前温水泡脚，促进循环。",
                     "久坐久站都要定时活动，别让下肢一直不动。"],
                    ["多吃山楂、黑木耳、洋葱、醋等活血通络的食物，饮食清淡。",
                     "少吃油腻高盐，不抽烟，酒尽量不喝。"],
                    ["坚持有氧运动：快走、慢跑、太极，让气血动起来。",
                     "拉伸和扩胸运动每天做，缓解肩颈僵硬。"],
                    ["少生闷气，有话说出来；情绪压抑时多走动、多交流。"])
        case "气郁质":
            plan = (["固定作息，睡前一小时放下工作和手机，给情绪降速。",
                     "睡不着时不硬躺，起来活动一会儿再睡。"],
                    ["多吃柑橘、佛手、玫瑰花茶、芹菜等疏肝理气的食物。",
                     "少喝酒、少吃辛辣油腻，晚饭清淡。"],
                    ["跑步、跳舞、球类等能出汗能发泄的运动最合适。",
                     "多去户外和绿地，晒太阳对情绪有帮助。"],
                    ["培养一个能投入的爱好，多和朋友家人聊天；长期情绪低落、失眠要寻求专业帮助。"])
        case "特禀质":
            plan = (["保持卧室清洁、勤换床品，减少尘螨；花粉季关窗、戴口罩。",
                     "作息规律，睡眠足了抵抗力更稳。"],
                    ["记录自己的过敏原，避开明确过敏的食物和环境，不盲目忌口。",
                     "饮食均衡新鲜，少吃加工食品和不明成分的补品。"],
                    ["选室内或空气好的时段运动，雾霾和花粉高峰减少户外剧烈运动。",
                     "运动循序渐进，出现喘、痒、肿立刻停下。"],
                    ["过敏发作时别焦虑，按既往医生交代处理；新出现的严重过敏反应要及时就医。"])
        default:
            plan = (["保持规律作息，23 点前睡，睡满 7 小时左右。",
                     "午休 20 分钟左右，不贪睡。"],
                    ["饮食均衡，粗细搭配，多吃蔬菜水果，七八分饱。",
                     "少油少盐少糖，酒能免则免。"],
                    ["每周至少 150 分钟中等强度活动，快走、骑车、游泳都可以。",
                     "久坐每一小时起身活动。"],
                    ["保持好心情，多社交多户外；压力大时用运动和休息调节。"])
        }
        var sections = [
            Section(title: "作息保养", items: plan.sleep),
            Section(title: "饮食保养", items: plan.food),
            Section(title: "运动保养", items: plan.move),
            Section(title: "情绪保养", items: plan.mood)
        ]
        if let sleep = inputs.sleepHours, sleep < 6.5 {
            sections[0] = Section(title: sections[0].title,
                                  items: ["先把睡眠补到 7 小时以上，这是当前最优先的一件事。"] + sections[0].items)
        }
        if let steps = inputs.steps, steps < 4000 {
            sections[2] = Section(title: sections[2].title,
                                  items: sections[2].items + ["今天步数偏少，晚饭后散步 20 分钟补上。"])
        }
        return sections
    }

    private static func retestItems(_ inputs: Inputs, tier: PulseReportQuality.Tier) -> [String] {
        var items = [
            "固定在晨起或睡前安静时测，同一只手、同一姿势，结果才可比。",
            "每次测前休息 5 分钟，不刚运动完、不刚喝咖啡时测。",
            "连续测 3 天以上看常见倾向，单次结果受睡眠和情绪影响大。"
        ]
        if inputs.historyCount < 3 {
            items.append("你目前把脉记录还少，测满 3 次后报告会给出常见倾向，更可靠。")
        }
        if let cv = inputs.intervalCV, cv > 0.09 {
            items.append("本次节律波动较大，建议今天安静状态下再测一次确认。")
        }
        if tier == .low {
            items.insert("本次信号质量偏低，优先今天安静状态下复测一次，两次对照后再看倾向性保养。", at: 0)
        } else if tier == .high {
            items.append("本次三轮一致，不用马上重测；保持固定时段、每周 2–3 次看趋势。")
        }
        return items
    }

    private static func accuracyItems(_ inputs: Inputs, tier: PulseReportQuality.Tier) -> [String] {
        var items: [String] = []
        let lowConfidence = inputs.confidenceText?.contains("可信度：低") == true
            || inputs.confidenceText?.contains("中低") == true
        if lowConfidence || inputs.primaryTendency == nil {
            items.append("本次可信度不高：戴手表睡一晚同步睡眠、心率、血氧后再测，依据会明显变多。")
        }
        if !inputs.questionnaireDone {
            items.append("答一次九种体质问卷（约 3 分钟）做校准，之后每次推测都会参考它，不用重复答。")
        }
        if inputs.historyCount < 3 {
            items.append("多测几次：3 次以上取常见倾向，偶然一次的偏差会被平均掉。")
        }
        if tier == .low {
            items.append("信号质量偏低多半是漏光、手指移动或没盖严：暗处、两指盖严、测时不说话不动，再测一次。")
        }
        if inputs.roundCount == 1 {
            items.append("本次是单轮测量，没有重复性对照；精准三轮能给出轮间一致性，结果更可信。")
        }
        if inputs.hrvSDNN == nil || inputs.sleepHours == nil {
            items.append("手表 HRV 或睡眠数据缺失，戴表睡觉并同步后补齐。")
        }
        return items
    }

    private static let redFlags: [String] = [
        "出现胸痛、胸闷压榨感、呼吸困难、嘴唇发紫，立即就医或拨打 120，不等复测。",
        "血氧多次复测仍低于 94%，或伴气短、头晕，及时就医。",
        "心率持续过快或过慢并伴心慌、头晕、黑蒙、乏力，及时就医。",
        "节律明显不齐并伴不适，或手表多次提示心律不齐迹象，去医院做心电图确认。",
        "以上保养是养生参考，不能替代看病；身体明显不舒服时先就医，不靠把脉结果判断。"
    ]
}
