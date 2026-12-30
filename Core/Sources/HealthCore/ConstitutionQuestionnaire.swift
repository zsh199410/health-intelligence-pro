import Foundation

/// Stable question identities and table mappings; repeated scoring items share
/// one answer. Wording is kept separate from the score calculator.
public enum ConstitutionQuestionnaire {
    public typealias C = ConstitutionStandardScore
    public struct Question: Identifiable, Equatable, Sendable {
        public let id: String
        public let text: String
    }
    public static let mappings: [C.Table: [String]] = [
        .balanced: ["energy", "fatigue", "lowMood", "coldTolerance"],
        .qi: ["fatigue", "shortBreath", "palpitations"],
        .yang: ["coldBack", "coldClothing", "coldTolerance"],
        .yin: ["bodyHeat", "drySkinLips", "cheekRed"],
        .phlegm: ["heavyBody", "softAbdomen", "stickyMouth"],
        .dampHeat: ["oilyFace", "urineHeat", "applicable"],
        .stasis: ["pain", "darkFace", "darkLips"],
        .stagnation: ["lowMood", "anxious", "sensitive"],
        .special: ["sneeze", "allergy", "hives", "scratch"]
    ]
    private static let wording: [String: String] = [
        "energy":"您精力充沛吗？", "fatigue":"您容易疲乏吗？", "lowMood":"您感到闷闷不乐、情绪低沉吗？",
        "shortBreath":"您容易气短（呼吸短促，接不上气）吗？", "palpitations":"您容易心慌吗？",
        "coldBack":"您胃脘部、背部或腰膝部怕冷吗？", "coldClothing":"您感到怕冷、衣服比别人穿得多吗？",
        "coldTolerance":"您比一般人耐受不了寒冷（冬天的寒冷，夏天的冷空调、电扇等）吗？",
        "bodyHeat":"您感觉身体、脸上发热吗？", "drySkinLips":"您皮肤或口唇干吗？", "cheekRed":"您面部两颧潮红或偏红吗？",
        "heavyBody":"您感到身体沉重不轻松或不爽快吗？", "softAbdomen":"您腹部肥满松软吗？", "stickyMouth":"您嘴里有黏黏的感觉吗？",
        "oilyFace":"您面部或鼻部有油腻感或者油亮发光吗？", "urineHeat":"您小便时尿道有发热感、尿色浓（深）吗？",
        "pain":"您身体上有哪里疼痛吗？", "darkFace":"您面色晦暗或容易出现褐斑吗？", "darkLips":"您口唇颜色偏暗吗？",
        "anxious":"您容易精神紧张、焦虑不安吗？", "sensitive":"您多愁善感、感情脆弱吗？",
        "sneeze":"您没有感冒时也会打喷嚏吗？", "allergy":"您容易过敏（对药物、食物、气味、花粉或在季节交替、气候变化时）吗？", "hives":"您的皮肤容易起荨麻疹（风团、风疹块、风疙瘩）吗？", "scratch":"您的皮肤一抓就红，并出现抓痕吗？"
    ]
    public static func questions(applicable: C.ApplicableItem?) -> [Question] {
        var seen = Set<String>()
        return C.Table.allCases.flatMap { mappings[$0] ?? [] }.filter { seen.insert($0).inserted }.map { id in
            Question(id: id, text: id == "applicable" ? (applicable == .a6item3 ? "您带下色黄（白带颜色发黄）吗？" : "您的阴囊部位潮湿吗？") : wording[id] ?? "")
        }
    }
    public static func answers(_ values: [String: Int], applicable: C.ApplicableItem?) -> [C.Table: [Int]]? {
        let keys = Set(questions(applicable: applicable).map(\.id))
        guard applicable != nil, Set(values.keys) == keys, values.values.allSatisfy({ (1...5).contains($0) }) else { return nil }
        return Dictionary(uniqueKeysWithValues: C.Table.allCases.map { table in (table, (mappings[table] ?? []).compactMap { values[$0] }) })
    }
    public struct Draft: Codable, Equatable, Sendable {
        public let revision: String
        public var applicable: C.ApplicableItem?
        public var values: [String: Int]
        public var step: Int
        public var modifiedAt: Date
        public init(applicable: C.ApplicableItem? = nil, values: [String: Int] = [:], step: Int = 0, modifiedAt: Date = Date()) {
            self.revision = C.questionnaireRevision
            self.applicable = applicable; self.values = values; self.step = step; self.modifiedAt = modifiedAt
        }
        public var isValid: Bool {
            let questions = ConstitutionQuestionnaire.questions(applicable: applicable)
            return revision == C.questionnaireRevision && (0..<questions.count).contains(step) && modifiedAt.timeIntervalSince1970.isFinite &&
                Set(values.keys).isSubset(of: Set(questions.map(\.id))) && values.values.allSatisfy { (1...5).contains($0) }
        }
    }
}
