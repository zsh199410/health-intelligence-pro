import Foundation

/// Educational descriptions of traditional palpation terminology. These
/// are not sensor classifications, clinical diagnoses or treatment guidance.
public enum PulseKnowledge {
    public enum Category: String, CaseIterable, Codable, Sendable {
        case depth = "脉位"
        case rate = "至数"
        case rhythm = "节律"
        case shape = "形态与长度"
        case force = "力度"
        case texture = "指下感受"
    }
    public struct Entry: Identifiable, Equatable, Sendable {
        public let name: String
        public let category: Category
        public let description: String
        public var id: String { name }
        fileprivate init(_ name: String, _ category: Category, _ description: String) {
            self.name = name; self.category = category; self.description = description
        }
    }
    public static let entries: [Entry] = [
        .init("浮", .depth, "传统指轻按即可感到，重按相对减弱。"),
        .init("沉", .depth, "轻按不明显，需较深按压才能感到。"),
        .init("伏", .depth, "传统描述为位置极深，须仔细重按寻找。"),
        .init("迟", .rate, "传统描述为来去较慢，需结合呼吸及切诊条件。"),
        .init("数", .rate, "传统描述为来去较快，不等同于现代心动过速诊断。"),
        .init("疾", .rate, "至数较数脉更快的传统描述。部分二十八脉体系另列大脉，而非疾脉；大脉与疾脉不是同义词。"),
        .init("缓", .rate, "传统强调往来舒缓，部分语境也描述脉势。"),
        .init("促", .rhythm, "传统指较快的脉中出现不规则停顿。"),
        .init("结", .rhythm, "传统指较慢的脉中出现不规则停顿。"),
        .init("代", .rhythm, "传统描述为间歇停顿具有相对固定规律。"),
        .init("长", .shape, "传统触诊范围较长，超出通常所取部位。"),
        .init("短", .shape, "传统触诊范围偏短。"),
        .init("洪", .shape, "传统描述来势较盛、退势较弱且脉体较大。"),
        .init("细", .shape, "传统描述脉体细小而指下可辨。"),
        .init("弦", .shape, "传统描述指下端直、张力感较明显。"),
        .init("芤", .shape, "传统描述浮大而中央空虚的指感。"),
        .init("革", .shape, "传统描述浮取较紧张、内里空虚的指感。"),
        .init("牢", .shape, "传统描述沉取较明显，且较大、弦而有力。"),
        .init("动", .shape, "传统描述局部跳动感突出，范围较短。"),
        .init("虚", .force, "传统描述各按压层次的搏动总体无力。"),
        .init("实", .force, "传统描述不同按压层次均有较强搏动感。"),
        .init("微", .force, "传统描述细弱、搏动很难感知。"),
        .init("弱", .force, "传统描述位置较深、细软且无力。"),
        .init("濡", .force, "传统描述位置较浅、细软而力度不足。"),
        .init("散", .force, "传统描述浮取散漫，深按难以保持清晰指感。"),
        .init("滑", .texture, "传统描述指下往来较流利、圆滑。"),
        .init("涩", .texture, "传统描述往来不畅，指下感受较滞涩。"),
        .init("紧", .texture, "传统描述指下紧张、有绷紧感。")
    ]
    public static func search(_ query: String, category: Category? = nil) -> [Entry] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return entries.filter {
            (category == nil || $0.category == category) &&
            (term.isEmpty || $0.name.localizedCaseInsensitiveContains(term) ||
             $0.description.localizedCaseInsensitiveContains(term) ||
             $0.category.rawValue.localizedCaseInsensitiveContains(term))
        }
    }
}
