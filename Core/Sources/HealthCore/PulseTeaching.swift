import Foundation

/// Teaching-only symbolic palpation model. No camera samples, stored traces or
/// user measurement inputs are accepted by this API.
public enum PulseTeaching {
    public struct Profile: Equatable, Sendable {
        public let distinction: String
        public let comparison: String
        public let teaching: String
        public let layers: [Double]
        public let width: Double
        public let extent: Double
        public let pace: Double
        public let interrupted: Bool
        public let hollow: Bool
        public let source: String
    }
    public static func profile(_ name: String) -> Profile {
        let spec: (String, String, String, [Double], Double, Double, Double, Bool, Bool)
        switch name {
        case "浮": spec = ("轻取较明显，重按相对减弱。", "与濡：同可浮取，濡兼细软无力；与洪：洪兼脉体盛大。", "上层显著，深层减弱", [1,0.55,0.15],0.55,0.65,1,false,false)
        case "沉": spec = ("轻取不显，重按始得。", "与伏：伏比沉更深；与牢：牢兼大、弦、实。", "深层显著", [0.1,0.45,1],0.55,0.65,1,false,false)
        case "伏": spec = ("极深处方可触及，需专业切诊。", "与沉：深度更甚；不能靠加压手机来寻找。", "仅最深层示意", [0.03,0.1,0.75],0.45,0.6,1,false,false)
        case "迟": spec = ("至数较慢，古法结合一息至数描述。", "与缓：迟重在至数慢，缓兼从容和缓；不可直接套用古代呼吸计数。", "较慢的教学节拍", [0.6,0.7,0.6],0.55,0.65,0.65,false,false)
        case "数": spec = ("至数较快，需结合情境及指下特点。", "与疾：疾较数更快；不等同于现代心律诊断。", "较快的教学节拍", [0.6,0.7,0.6],0.55,0.65,1.5,false,false)
        case "疾": spec = ("至数较数脉更急。", "与大：疾描述至数，大描述脉体，二者不等义。", "更快的教学节拍", [0.6,0.7,0.6],0.55,0.65,2,false,false)
        case "缓": spec = ("往来从容和缓，须结合至数与脉势。", "与迟：缓不只指速度；与弱：缓不必无力。", "平缓节拍，仅示节奏", [0.6,0.7,0.6],0.6,0.7,0.85,false,false)
        case "虚": spec = ("三部举按总体无力，常兼大而软。", "与微：微兼细而难寻；与弱：弱兼沉细软。", "各层较弱", [0.25,0.25,0.2],0.7,0.7,1,false,false)
        case "实": spec = ("三部举按均较充实有力。", "与洪：实重在有力，洪兼来盛去衰；与牢：牢偏沉。", "各层较充实", [0.8,1,0.9],0.75,0.75,1,false,false)
        case "滑": spec = ("往来流利，指下圆滑，如珠滚盘。", "与动：动较短促、局部跳动；不能仅从圆形光学波判断。", "圆润光点往来示意", [0.6,0.75,0.6],0.6,0.75,1.1,false,false)
        case "涩": spec = ("往来艰涩，指下不畅，传统兼见细迟短。", "与结：涩重在指感，结重在迟中不规则停顿。", "不均匀的触感提示", [0.4,0.55,0.45],0.45,0.55,0.9,true,false)
        case "洪": spec = ("脉体大，来盛去衰，势如波涛。", "与大：洪兼脉势盛衰；与实：实强调举按有力。", "范围较宽，提示来盛去衰", [0.85,1,0.6],0.95,0.85,1,false,false)
        case "细": spec = ("脉体细如线，按之可辨。", "与微：细仍清楚，微更难辨；与弱：弱兼沉软无力。", "狭窄但清楚的范围", [0.6,0.7,0.6],0.2,0.7,1,false,false)
        case "弦": spec = ("端直而长，指下如按琴弦。", "与紧：弦较端直，紧有绷急转索感。", "端直的张力示意", [0.6,0.85,0.7],0.35,0.95,1,false,false)
        case "紧": spec = ("绷急有力，指下如按转索。", "与弦：紧强调绷急；不能从单通道振幅测出张力。", "绷急的张力示意", [0.8,0.95,0.7],0.45,0.75,1.15,false,false)
        case "濡": spec = ("浮而细软，轻取可得，重按减弱。", "与弱：濡在浮，弱在沉；与微：微更难辨。", "浅层细软", [0.5,0.2,0.05],0.25,0.65,1,false,false)
        case "弱": spec = ("沉而细软无力。", "与濡：深浅不同；与细：弱还兼软、无力。", "深层细软", [0.05,0.2,0.45],0.25,0.65,1,false,false)
        case "微": spec = ("极细极软，若有若无。", "与细：微更难触清；不能用光学低振幅代替。", "极弱细小的提示", [0.12,0.16,0.1],0.15,0.5,1,false,false)
        case "散": spec = ("浮散无根，稍按减弱，指下散漫。", "与芤：散无清楚边界，芤有浮大中空感。", "散漫、深按减弱", [0.5,0.12,0.02],0.9,0.9,0.9,true,false)
        case "芤": spec = ("浮大而中空，如按葱管。", "与革：芤偏软，革外层绷紧而中空。", "浮大中空符号", [0.8,0.35,0.1],0.85,0.7,1,false,true)
        case "革": spec = ("浮而搏指，外坚中空，如按鼓皮。", "与芤：外层张力较强；与牢：革浮、牢沉。", "外紧中空符号", [1,0.4,0.1],0.85,0.75,1,false,true)
        case "牢": spec = ("沉取实大、弦长而有力。", "与革：牢沉而革浮；与沉：牢兼大、弦、实。", "深层大而充实", [0.1,0.5,1],0.85,0.9,1,false,false)
        case "动": spec = ("应指滑数有力，范围较短，传统称厥厥动摇。", "与滑：动范围更短；与短：动兼局部跳动感。", "局部短范围跳动", [0.5,0.9,0.6],0.55,0.3,1.4,false,false)
        case "促": spec = ("数而时有一止，止无定数。", "与结：促较快、结较慢；与代：代强调较固定的歇止。", "快节拍与不定停顿（非ECG）", [0.6,0.7,0.6],0.55,0.65,1.5,true,false)
        case "结": spec = ("缓慢中时有一止，止无定数。", "与促：至数不同；与代：停顿规律不同。", "慢节拍与不定停顿（非ECG）", [0.6,0.7,0.6],0.55,0.65,0.65,true,false)
        case "代": spec = ("歇止相对有规律，止后复来。", "与促、结：代强调歇止相对规律；不得映射为某种心律失常。", "规律歇止提示（非ECG）", [0.6,0.7,0.6],0.55,0.65,1,true,false)
        case "长": spec = ("首尾端直，超过本位的触诊范围。", "与弦：长重范围，弦兼张力；手机单点不能测长度。", "较长触诊范围", [0.6,0.7,0.6],0.5,1,1,false,false)
        case "短": spec = ("首尾俱短，不能满于本位。", "与动：短重范围不足，动兼局部滑数跳动。", "较短触诊范围", [0.6,0.7,0.6],0.5,0.3,1,false,false)
        default: spec = ("脉体较大，是宽大指感的传统概括。", "大不等于疾：一个描述脉体，一个描述至数。", "较宽脉体示意", [0.7,0.8,0.7],0.95,0.8,1,false,false)
        }
        return Profile(distinction: spec.0, comparison: spec.1, teaching: spec.2, layers: spec.3, width: spec.4, extent: spec.5, pace: spec.6, interrupted: spec.7, hollow: spec.8,
                       source: "李时珍《濒湖脉学》二十七脉相关条目；李中梓《诊家正眼》脉象分类；现代《中医诊断学》脉诊章节。此处为编辑性释义，不是古籍原文或统一体系。")
    }
    public static func sensorBoundary(_ name: String) -> String {
        if ["迟", "数", "疾", "促", "结", "代"].contains(name) {
            return "现代传感器可记录频率或间期线索；当前App只输出通过质量门槛的光学描述，不据此自动命名传统脉象或心律失常。"
        }
        return "当前手机单点光学信号不能测得触诊深度、压力、范围长度、张力或中空指感；光学形态不等价于这些传统特征。"
    }
}
