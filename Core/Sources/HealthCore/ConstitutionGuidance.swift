import Foundation

/// Non-prescriptive lifestyle education. Separate from GB/T scoring clauses;
/// these suggestions do not treat disease or establish nutritional requirements.
public enum ConstitutionGuidance {
    public struct Content: Equatable, Sendable {
        public let characteristics: String
        public let daily: String
        public let observe: String
    }
    public static func content(_ type: ConstitutionStandardScore.Table) -> Content {
        switch type {
        case .balanced: return .init(characteristics: "问卷反映精力、情绪及冷热适应相对平衡。", daily: "保持规律作息、均衡饮食与适合自己的运动，不因问卷结果正常而忽略不适。", observe: "复测时关注作息、精力及情绪是否持续改变。")
        case .qi: return .init(characteristics: "问卷中疲乏、气短或心慌的回答较突出。", daily: "把活动分成可耐受的小段，保证休息，逐步增加日常步行；避免勉强完成训练。", observe: "记录活动耐受与休息后的变化；持续气短或心悸应结合实际医学检查。")
        case .yang: return .init(characteristics: "问卷中胃脘、背腰怕冷及耐寒较差的感受较突出。", daily: "按环境及时增减衣物，规律进餐与活动，避免过热取暖造成烫伤。", observe: "记录冷热感受及伴随疲劳；不据此判断甲状腺或其他器官功能。")
        case .yin: return .init(characteristics: "问卷中身体或脸发热、皮肤口唇干、面颊偏红的回答较突出。", daily: "保持作息规律，按口渴和活动补水；有心肾疾病需遵从既有饮水医嘱。", observe: "观察干燥与饮水、睡眠及环境的关系；持续明显口渴需另行评估。")
        case .phlegm: return .init(characteristics: "问卷中身体沉重、腹部肥满松软或口黏的回答较突出。", daily: "规律进餐，减少含糖饮料，逐步增加可耐受的日常活动。", observe: "结合真实体重、活动和消化感受记录变化，不将此结果解释成血脂或代谢诊断。")
        case .dampHeat: return .init(characteristics: "问卷中面部油腻、排尿发热或尿色深及适用部位不适较突出。", daily: "规律作息、清洁与通风，饮食多样，避免用酒精或自行用药处理不适。", observe: "持续泌尿生殖部位不适需独立就诊，不能由问卷确定感染。")
        case .stasis: return .init(characteristics: "问卷中疼痛、面色晦暗或褐斑、口唇色暗的回答较突出。", daily: "保持适合自己的规律活动，避免久坐；不要据体质结果自行使用活血药或抗凝药。", observe: "持续疼痛或皮肤、口唇颜色改变应结合实际情况另行评估。")
        case .stagnation: return .init(characteristics: "问卷中低落、紧张或敏感的回答较突出。", daily: "保持睡眠与日间活动节律，安排社交、放松或可完成的小目标。", observe: "留意情绪持续时间及对生活的影响；问卷不能替代心理健康评估。")
        case .special: return .init(characteristics: "问卷中喷嚏、过敏及皮肤反应的回答较突出。", daily: "记录已知诱因，遵从已有过敏管理建议，不为调养而随意尝试新补品。", observe: "问卷不能确定具体过敏原；严重过敏反应需及时获得医疗帮助。")
        }
    }
    public static func confirmed(_ record: ConstitutionStandardScore.Record) -> [ConstitutionStandardScore.Result] {
        record.results.filter { $0.outcome == .yes || $0.outcome == .mostly }
    }
    public static func tendencies(_ record: ConstitutionStandardScore.Record) -> [ConstitutionStandardScore.Result] {
        record.results.filter { $0.outcome == .tendency }
    }
}
