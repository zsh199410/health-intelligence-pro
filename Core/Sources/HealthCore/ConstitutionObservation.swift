import Foundation

/// The official questionnaire text, scoring and permission have not been
/// verified. This independent observation diary cannot classify constitution.
public enum ConstitutionObservation {
    public static let schemaVersion = "observation-v1-not-GBT"
    public enum Kind: String, CaseIterable, Codable, Sendable {
        case balanced = "平和质"
        case qiDeficient = "气虚质"
        case yangDeficient = "阳虚质"
        case yinDeficient = "阴虚质"
        case phlegmDamp = "痰湿质"
        case dampHeat = "湿热质"
        case bloodStasis = "血瘀质"
        case qiStagnation = "气郁质"
        case special = "特禀质"
        public var observationPrompt: String {
            switch self {
            case .balanced: return "记录近期精神、休息与日常活动的总体感受。"
            case .qiDeficient: return "记录日常活动后是否容易感到疲倦。"
            case .yangDeficient: return "记录不同环境下对冷热的主观感受。"
            case .yinDeficient: return "记录近期口咽或皮肤干燥的体验。"
            case .phlegmDamp: return "记录身体沉重或困倦的主观体验。"
            case .dampHeat: return "记录闷热环境下的身体感受。"
            case .bloodStasis: return "记录近期皮肤外观变化或局部不适。"
            case .qiStagnation: return "记录情绪与紧张感的变化。"
            case .special: return "记录接触不同环境或食物后出现的感受；不要主动接触过敏原。"
            }
        }
    }
    public enum Answer: String, CaseIterable, Codable, Sendable {
        case none = "没有", occasional = "偶尔", sometimes = "有时", often = "经常", unsure = "不确定"
    }
    public struct Record: Codable, Equatable, Identifiable, Sendable {
        public let id: UUID
        public let date: Date
        public let version: String
        public let answers: [Kind: Answer]
        public init?(id: UUID = UUID(), date: Date, answers: [Kind: Answer]) {
            guard Kind.allCases.allSatisfy({ answers[$0] != nil }) else { return nil }
            self.id = id; self.date = date; version = ConstitutionObservation.schemaVersion; self.answers = answers
        }
    }
}
