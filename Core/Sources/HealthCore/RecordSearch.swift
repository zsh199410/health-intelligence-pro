import Foundation

/// 记录页检索与新鲜度分类的纯逻辑：别名匹配（搜「血氧饱和度」「spo2」
/// 也能找到血氧）、大小写与空格不敏感；无记录与陈旧严格区分，
/// 陈旧不等于正常、暂无不等于正常。
public enum RecordSearch {
    /// 归一化：去首尾与内部空格、转小写。中文不受影响。
    public static func normalized(_ text: String) -> String {
        text.lowercased().filter { !$0.isWhitespace }
    }

    /// 指标常用别名（口语/英文缩写），按指标 id 索引。
    public static func aliases(forMetricID id: String) -> [String] {
        switch id {
        case "heartRate": return ["心跳", "脉搏", "hr"]
        case "restingHeartRate": return ["静息", "rhr"]
        case "hrv": return ["心率变异", "变异性", "sdnn"]
        case "oxygenSaturation": return ["血氧饱和度", "spo2", "氧饱和"]
        case "respiratoryRate": return ["呼吸", "呼吸率"]
        case "systolic": return ["血压", "高压"]
        case "diastolic": return ["血压", "低压"]
        case "bloodGlucose": return ["糖", "glucose"]
        case "bodyMass": return ["重量", "weight"]
        case "bodyMassIndex": return ["体质指数", "bmi"]
        case "stepCount": return ["步数", "走路"]
        case "activeEnergy": return ["活动量", "卡路里", "热量"]
        case "sleepingWristTemperature": return ["腕温", "体温"]
        case "vo2Max": return ["最大摄氧", "心肺"]
        default: return []
        }
    }

    /// 任一字段包含归一化后的关键词即命中；空关键词恒命中。
    public static func matches(query: String, fields: [String]) -> Bool {
        let needle = normalized(query)
        if needle.isEmpty { return true }
        return fields.contains { normalized($0).contains(needle) }
    }

    public static func metricMatches(query: String, id: String, name: String,
                                     unitText: String, groupName: String) -> Bool {
        matches(query: query,
                fields: [name, id, unitText, groupName] + aliases(forMetricID: id))
    }

    public static func journalMatches(query: String, title: String,
                                      detail: String, categoryName: String) -> Bool {
        matches(query: query, fields: [title, detail, categoryName])
    }
}

/// 最近一次记录的新鲜度。阈值只用于筛选呈现，不作健康判断。
public enum RecordFreshness: String, CaseIterable, Sendable {
    case recent = "近 7 天有记录"
    case stale = "超过 7 天未更新"
    case missing = "暂无记录"

    public static func classify(recordedAt: Date?, now: Date) -> RecordFreshness {
        guard let recordedAt, recordedAt.timeIntervalSince1970.isFinite else { return .missing }
        // 未来时间戳按最近处理，不误报陈旧。
        return now.timeIntervalSince(recordedAt) <= 7 * 24 * 3600 ? .recent : .stale
    }
}
