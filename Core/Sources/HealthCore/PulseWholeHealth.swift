import Foundation

/// Educational TCM functional concepts, not anatomical organ test results.
public enum PulseOrganKnowledge {
    public enum Group: String, CaseIterable, Sendable { case zang = "五脏", fu = "六腑" }
    public struct Entry: Identifiable, Equatable, Sendable {
        public let name: String
        public let group: Group
        public let theory: String
        public let observation: String
        public var id: String { name }
        fileprivate init(_ name: String, _ group: Group, _ theory: String, _ observation: String) {
            self.name = name; self.group = group; self.theory = theory; self.observation = observation
        }
    }
    public static let entries: [Entry] = [
        .init("心", .zang, "传统理论讨论血脉与神志。", "记录活动耐受、心悸或胸部不适；实际心电和脉率单列。"),
        .init("肝", .zang, "传统理论讨论疏泄与藏血。", "记录情绪、睡眠及身体不适；肝功能需独立医学检查。"),
        .init("脾", .zang, "传统理论讨论运化与统血。", "记录食欲、餐后感受及排便情况；不等同于解剖学脾脏。"),
        .init("肺", .zang, "传统理论讨论气、呼吸及宣降。", "记录呼吸感受；实际呼吸频率和血氧单列。"),
        .init("肾", .zang, "传统理论讨论藏精及水液代谢。", "记录排尿、活动感受；肾功能需独立医学检查。"),
        .init("胆", .fu, "传统理论讨论胆汁与决断。", "记录进食后的感受；胆道情况不能由光学脉搏推断。"),
        .init("胃", .fu, "传统理论讨论受纳与腐熟水谷。", "记录食欲、反酸、餐后不适。"),
        .init("小肠", .fu, "传统理论讨论受盛与化物。", "记录腹部感受、饮食和排便变化。"),
        .init("大肠", .fu, "传统理论讨论传导与排泄。", "记录排便频率及性状变化。"),
        .init("膀胱", .fu, "传统理论讨论贮尿与排尿。", "记录排尿次数、疼痛及其他变化。"),
        .init("三焦", .fu, "传统理论中的整体功能概念，涉及气化与水液通行。", "记录总体感受；不是可由 PPG 测得的独立解剖器官。")
    ]
    public static func search(_ query: String) -> [Entry] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return entries.filter { q.isEmpty || $0.name.contains(q) || $0.theory.contains(q) || $0.observation.contains(q) || $0.group.rawValue.contains(q) }
    }
}

/// User-entered symptom diary; it has no diagnostic mapping or inferred score.
public enum PulseWellnessDiary {
    public enum Domain: String, Codable, CaseIterable, Sendable {
        case energy = "精力与疲劳", sleep = "睡眠", mood = "情绪与压力", activity = "活动耐受"
        case breathing = "呼吸感受", chest = "心悸与胸部感受", appetite = "食欲与消化"
        case bowel = "排便变化", urine = "排尿变化", pain = "疼痛与身体不适"
        case temperature = "冷热感受", skin = "皮肤变化"
    }
    public enum Response: String, Codable, CaseIterable, Sendable {
        case noConcern = "无明显不适", mild = "轻微不适", noticeable = "明显不适", unsure = "不确定"
    }
    public struct Entry: Codable, Equatable, Identifiable, Sendable {
        public let id: UUID
        public let date: Date
        public let responses: [Domain: Response]
        public let note: String
        public init?(id: UUID = UUID(), date: Date, responses: [Domain: Response], note: String) {
            guard !responses.isEmpty || !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            self.id = id; self.date = date; self.responses = responses
            self.note = String(note.prefix(1000))
        }
    }
}
