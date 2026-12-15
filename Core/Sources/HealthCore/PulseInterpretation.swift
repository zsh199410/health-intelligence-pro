import Foundation

/// Deterministic, fact-only interpretation of one pulse assessment.
///
/// This is the fact layer for the report's AI interpretation panel: every
/// sentence is generated from an input field, numbers appear exactly as
/// measured, and missing inputs are named instead of being filled in.
/// It makes no diagnosis and invents no values. An on-device language
/// model may rephrase `factLines`, but must not add facts beyond them.
public enum PulseInterpretation {
    public struct Inputs: Equatable, Sendable {
        public var rate: Double?
        public var intervalCV: Double?
        public var relativeAmplitude: Double?
        public var riseSeconds: Double?
        public var widthSeconds: Double?
        public var adjacentSimilarity: Double?
        public var tendencyPrimary: String?
        public var tendencySecondary: String?
        public var tendencyScore: Double?
        public var tendencyReasons: [String]
        public var tendencyConfidence: String?
        public var restingHeartRate: Double?
        public var hrvSDNN: Double?
        public var respiratoryRate: Double?
        public var oxygenSaturation: Double?
        public var sleepHours: Double?
        public var baselineDifference: Double?
        public var baselineDays: Int?

        public init(rate: Double? = nil, intervalCV: Double? = nil,
                    relativeAmplitude: Double? = nil, riseSeconds: Double? = nil,
                    widthSeconds: Double? = nil, adjacentSimilarity: Double? = nil,
                    tendencyPrimary: String? = nil, tendencySecondary: String? = nil,
                    tendencyScore: Double? = nil, tendencyReasons: [String] = [],
                    tendencyConfidence: String? = nil,
                    restingHeartRate: Double? = nil, hrvSDNN: Double? = nil,
                    respiratoryRate: Double? = nil, oxygenSaturation: Double? = nil,
                    sleepHours: Double? = nil,
                    baselineDifference: Double? = nil, baselineDays: Int? = nil) {
            self.rate = rate
            self.intervalCV = intervalCV
            self.relativeAmplitude = relativeAmplitude
            self.riseSeconds = riseSeconds
            self.widthSeconds = widthSeconds
            self.adjacentSimilarity = adjacentSimilarity
            self.tendencyPrimary = tendencyPrimary
            self.tendencySecondary = tendencySecondary
            self.tendencyScore = tendencyScore
            self.tendencyReasons = tendencyReasons
            self.tendencyConfidence = tendencyConfidence
            self.restingHeartRate = restingHeartRate
            self.hrvSDNN = hrvSDNN
            self.respiratoryRate = respiratoryRate
            self.oxygenSaturation = oxygenSaturation
            self.sleepHours = sleepHours
            self.baselineDifference = baselineDifference
            self.baselineDays = baselineDays
        }
    }

    public struct Result: Equatable, Sendable {
        /// Rule-generated Chinese paragraphs, shown before any AI rephrase.
        public let paragraphs: [String]
        /// One fact per line; the only material an AI rephrase may use.
        public let factLines: [String]
        /// Names of inputs that were unavailable and therefore not used.
        public let missingItems: [String]

        public var textLines: [String] {
            ["AI 解读 · 事实层（本机规则生成，只解释实测，不诊断）"]
                + paragraphs
                + ["缺失未纳入：" + (missingItems.isEmpty ? "无" : missingItems.joined(separator: "、")) + "。缺失不等于正常。"]
        }
    }

    private static func valid(_ value: Double?) -> Double? {
        guard let value, value.isFinite, value > 0 else { return nil }
        return value
    }

    private static func fmt(_ value: Double, _ digits: Int = 0) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = digits
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    public static func generate(_ inputs: Inputs) -> Result {
        var paragraphs: [String] = []
        var facts: [String] = []
        var missing: [String] = []

        // Pulse rate and rhythm.
        if let rate = valid(inputs.rate) {
            var sentence = "本次光学把脉脉率 " + fmt(rate) + " 次/分"
            facts.append("本次光学脉率 " + fmt(rate) + " 次/分")
            if let cv = valid(inputs.intervalCV) {
                sentence += "，峰间距变异系数 " + fmt(cv * 100, 1) + "%"
                facts.append("峰间距变异系数 " + fmt(cv * 100, 1) + "%")
                sentence += cv < 0.05 ? "，本次节律较整齐" : (cv < 0.10 ? "，本次节律有一定波动" : "，本次节律波动较明显，复测更可靠")
            } else {
                missing.append("节律变异")
            }
            paragraphs.append(sentence + "。")
        } else {
            missing.append("本次脉率")
            paragraphs.append("本次没有有效脉率，解读只依据下方已有的手表实测；遮光重测成功后会补上脉率与节律。")
        }

        // Waveform shape.
        var shapeParts: [String] = []
        if let amplitude = valid(inputs.relativeAmplitude) {
            shapeParts.append("相对振幅 " + fmt(amplitude * 100, 1) + "%")
            facts.append("波形相对振幅 " + fmt(amplitude * 100, 1) + "%")
        }
        if let rise = valid(inputs.riseSeconds) {
            shapeParts.append("升支 " + fmt(rise * 1000) + " 毫秒")
            facts.append("波形升支 " + fmt(rise * 1000) + " 毫秒")
        }
        if let width = valid(inputs.widthSeconds) {
            shapeParts.append("半高波宽 " + fmt(width * 1000) + " 毫秒")
            facts.append("波形半高宽 " + fmt(width * 1000) + " 毫秒")
        }
        if let similarity = valid(inputs.adjacentSimilarity) {
            shapeParts.append("相邻波形一致性 " + fmt(similarity * 100) + "%")
            facts.append("相邻波形一致性 " + fmt(similarity * 100) + "%")
        }
        if shapeParts.isEmpty {
            missing.append("波形形态")
        } else {
            paragraphs.append("本次波形形态：" + shapeParts.joined(separator: "、")
                + "。形态量来自光学亮度几何，不是压力或传统脉力。")
        }

        // Constitution tendency.
        if let primary = inputs.tendencyPrimary, !primary.isEmpty {
            var sentence = "体质倾向推测为" + primary + "倾向"
            facts.append("体质倾向推测 " + primary)
            if let score = valid(inputs.tendencyScore) {
                sentence += "（" + fmt(score) + " 分）"
                facts.append("主倾向分数 " + fmt(score) + " 分")
            }
            if let secondary = inputs.tendencySecondary, !secondary.isEmpty {
                sentence += "，次倾向" + secondary
                facts.append("次倾向 " + secondary)
            }
            if !inputs.tendencyReasons.isEmpty {
                sentence += "；主要依据：" + inputs.tendencyReasons.joined(separator: "；")
                facts.append("倾向依据：" + inputs.tendencyReasons.joined(separator: "；"))
            }
            if let confidence = inputs.tendencyConfidence, !confidence.isEmpty {
                facts.append("倾向可信度说明：" + confidence)
            }
            paragraphs.append(sentence + "。这是实测启发式推测，不是国标问卷判定，也不是疾病诊断。")
        } else {
            missing.append("体质倾向")
        }

        // Watch measurements.
        var watchParts: [String] = []
        if let resting = valid(inputs.restingHeartRate) {
            watchParts.append("静息心率 " + fmt(resting) + " 次/分")
            facts.append("手表静息心率 " + fmt(resting) + " 次/分")
        } else { missing.append("静息心率") }
        if let hrv = valid(inputs.hrvSDNN) {
            watchParts.append("HRV SDNN " + fmt(hrv) + " 毫秒")
            facts.append("手表 HRV SDNN " + fmt(hrv) + " 毫秒")
        } else { missing.append("HRV") }
        if let respiratory = valid(inputs.respiratoryRate) {
            watchParts.append("呼吸频率 " + fmt(respiratory) + " 次/分")
            facts.append("手表呼吸频率 " + fmt(respiratory) + " 次/分")
        } else { missing.append("呼吸频率") }
        if let oxygen = valid(inputs.oxygenSaturation), oxygen <= 100 {
            watchParts.append("血氧 " + fmt(oxygen) + "%")
            facts.append("手表血氧 " + fmt(oxygen) + "%")
        } else { missing.append("血氧") }
        if let sleep = valid(inputs.sleepHours) {
            watchParts.append("最近一夜主睡眠 " + fmt(sleep, 1) + " 小时")
            facts.append("最近一夜主睡眠 " + fmt(sleep, 1) + " 小时")
        } else { missing.append("睡眠") }
        if watchParts.isEmpty {
            paragraphs.append("手表实测暂无可用读数，本段不做推断。")
        } else {
            paragraphs.append("手表实测：" + watchParts.joined(separator: "、")
                + "。这些是各自时间的独立读数，与本次把脉不是逐搏同步。")
        }

        // Personal baseline deviation (resting heart rate).
        if let difference = inputs.baselineDifference, difference.isFinite,
           let days = inputs.baselineDays, days > 0 {
            let direction = difference > 0 ? "高于" : (difference < 0 ? "低于" : "等于")
            let amount = fmt(abs(difference))
            paragraphs.append("最近静息心率" + direction + "同来源 " + String(days)
                + " 日个人基线中位数 " + amount + " 次/分；只提示变化，原因不能由这一差值确定。")
            facts.append("静息心率较 " + String(days) + " 日个人基线" + direction + " " + amount + " 次/分")
        } else {
            missing.append("个人基线偏离")
        }

        paragraphs.append("以上只解释本次与近期实测，不作疾病或中医辨证诊断；持续不适请就医评估。")
        return Result(paragraphs: paragraphs, factLines: facts, missingItems: missing)
    }
}

// MARK: - Build 64 追问

extension PulseInterpretation {
    /// 三个固定追问。回答仍是事实层：只引用输入字段，
    /// 端侧模型改写只能用返回的 factLines。
    public enum Question: String, CaseIterable, Equatable, Sendable {
        case whyTendency = "为什么是这个倾向"
        case changeSinceLast = "和上次比变了什么"
        case whatToWatch = "我该注意什么"
    }

    /// 上一次把脉档案的最小摘要（由调用方从本地档案取）。
    public struct Previous: Equatable, Sendable {
        public var rate: Double?
        public var tendencyPrimary: String?
        public var dateText: String?
        public init(rate: Double? = nil, tendencyPrimary: String? = nil,
                    dateText: String? = nil) {
            self.rate = rate
            self.tendencyPrimary = tendencyPrimary
            self.dateText = dateText
        }
    }

    public static func followUp(_ question: Question, inputs: Inputs,
                                previous: Previous? = nil,
                                carePriorities: [String] = [],
                                redFlags: [String] = []) -> Result {
        switch question {
        case .whyTendency:
            return whyTendency(inputs)
        case .changeSinceLast:
            return changeSinceLast(inputs, previous: previous)
        case .whatToWatch:
            return whatToWatch(carePriorities: carePriorities, redFlags: redFlags)
        }
    }

    private static func whyTendency(_ inputs: Inputs) -> Result {
        guard let primary = inputs.tendencyPrimary, !primary.isEmpty else {
            return Result(
                paragraphs: ["本次还没有体质倾向推测：需要先有一次有效把脉。遮光、两指盖严测成功后，这里会逐条列出推测依据。"],
                factLines: [],
                missingItems: ["体质倾向"])
        }
        var paragraphs: [String] = []
        var facts: [String] = ["体质倾向推测 " + primary]
        var head = "推测为" + primary + "倾向"
        if let score = valid(inputs.tendencyScore) {
            head += "（" + fmt(score) + " 分）"
            facts.append("主倾向分数 " + fmt(score) + " 分")
        }
        if let secondary = inputs.tendencySecondary, !secondary.isEmpty {
            head += "，次倾向" + secondary
            facts.append("次倾向 " + secondary)
        }
        paragraphs.append(head + "。")
        if inputs.tendencyReasons.isEmpty {
            paragraphs.append("本次没有记录到逐条依据，只保留了倾向结论；下次把脉成功后依据会逐条列在这里。")
        } else {
            paragraphs.append("依据逐条如下，每条都来自本次或近期实测：")
            for reason in inputs.tendencyReasons {
                paragraphs.append("· " + reason)
                facts.append("倾向依据：" + reason)
            }
        }
        if let confidence = inputs.tendencyConfidence, !confidence.isEmpty {
            paragraphs.append(confidence)
            facts.append("倾向可信度说明：" + confidence)
        }
        paragraphs.append("这是实测启发式推测，不是国标问卷判定，也不是疾病诊断；答一次问卷校准、多测几次取常见倾向会更可靠。")
        return Result(paragraphs: paragraphs, factLines: facts, missingItems: [])
    }

    private static func changeSinceLast(_ inputs: Inputs, previous: Previous?) -> Result {
        var facts: [String] = []
        if let rate = valid(inputs.rate) {
            facts.append("本次光学脉率 " + fmt(rate) + " 次/分")
        }
        if let primary = inputs.tendencyPrimary, !primary.isEmpty {
            facts.append("本次体质倾向推测 " + primary)
        }
        guard let previous else {
            return Result(
                paragraphs: ["这是第一次记录，还没有上次把脉可以对比。从下一次开始，这里会给出脉率差值和倾向有没有变。"],
                factLines: facts,
                missingItems: ["上次把脉记录"])
        }
        var paragraphs: [String] = []
        var missing: [String] = []
        let when = previous.dateText.map { "上次（" + $0 + "）" } ?? "上次"
        if let current = valid(inputs.rate), let last = valid(previous.rate) {
            let diff = current - last
            let direction = diff > 0 ? "快了" : (diff < 0 ? "慢了" : "一样")
            let amount = diff == 0 ? "" : " " + fmt(abs(diff)) + " 次/分"
            paragraphs.append("脉率：本次 " + fmt(current) + " 次/分，" + when + " "
                + fmt(last) + " 次/分，" + direction + amount + "。")
            facts.append(when + "脉率 " + fmt(last) + " 次/分")
            facts.append("脉率差值 " + fmt(diff) + " 次/分")
        } else {
            missing.append("可比脉率")
            paragraphs.append("脉率暂时比不了：本次或上次缺有效脉率，缺失不等于没有变化。")
        }
        if let current = inputs.tendencyPrimary, !current.isEmpty,
           let last = previous.tendencyPrimary, !last.isEmpty {
            if current == last {
                paragraphs.append("体质倾向：两次都是" + current + "倾向，没有变。")
            } else {
                paragraphs.append("体质倾向：" + when + "是" + last + "倾向，本次是"
                    + current + "倾向。单次变化可能来自睡眠、活动与测量环境，连续多次同向才更可信。")
            }
            facts.append(when + "体质倾向推测 " + last)
        } else {
            missing.append("可比体质倾向")
            paragraphs.append("体质倾向暂时比不了：本次或上次缺倾向推测。")
        }
        paragraphs.append("对比只用两次实测，不判断好转或恶化；持续不适请就医评估。")
        return Result(paragraphs: paragraphs, factLines: facts, missingItems: missing)
    }

    private static func whatToWatch(carePriorities: [String],
                                    redFlags: [String]) -> Result {
        var paragraphs: [String] = []
        var facts: [String] = []
        var missing: [String] = []
        let priorities = carePriorities.filter { !$0.isEmpty }
        if priorities.isEmpty {
            missing.append("保养优先项")
            paragraphs.append("保养优先项暂时没有生成：先完成一次有效把脉，结果页会按倾向给出作息、饮食、运动、情绪建议。")
        } else {
            paragraphs.append("先注意这几件（来自本次保养方案）：")
            for item in priorities {
                paragraphs.append("· " + item)
                facts.append("保养优先项：" + item)
            }
        }
        let flags = redFlags.filter { !$0.isEmpty }
        if flags.isEmpty {
            missing.append("就医提醒")
        } else {
            paragraphs.append("出现下面情况不要等复测，及时就医：")
            for flag in flags {
                paragraphs.append("· " + flag)
                facts.append("就医提醒：" + flag)
            }
        }
        paragraphs.append("以上是养生参考，不是诊断或治疗，不含用药建议。")
        return Result(paragraphs: paragraphs, factLines: facts, missingItems: missing)
    }
}
