import Foundation

/// Direct constitution-tendency inference from this pulse measurement plus
/// recent watch measurements. This is a transparent heuristic tendency for
/// the user's own reference: it is NOT the GB/T 46939-2025 questionnaire
/// determination and NOT a medical diagnosis. Every point comes from a
/// named, inspectable rule over measured values; missing inputs simply
/// contribute nothing and lower the stated confidence.
public enum PulseConstitutionTendency {
    /// NumberFormatter is available on the package's macOS test deployment
    /// target, unlike the newer FormatStyle APIs.
    fileprivate static func formatted(_ value: Double, maximumFractionDigits: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = maximumFractionDigits
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }
    public struct Inputs: Equatable, Sendable {
        public var rate: Double
        public var intervalCV: Double
        public var restingHeartRate: Double?
        public var hrvSDNN: Double?
        public var respiratoryRate: Double?
        public var oxygenSaturation: Double?
        public var wristTemperature: Double?
        public var bodyTemperature: Double?
        public var sleepHours: Double?
        public var bodyFatPercentage: Double?
        public var steps: Double?
        /// Waveform shape from PulseWaveformMorphology (optical, uncalibrated).
        public var relativeAmplitude: Double?
        public var riseSeconds: Double?
        public var widthSeconds: Double?
        public var adjacentSimilarity: Double?
        /// Primary constitution from a previously completed GB/T questionnaire,
        /// used only as calibration weight, never as a substitute measurement.
        public var questionnairePrimary: String?

        public init(rate: Double, intervalCV: Double,
                    restingHeartRate: Double? = nil, hrvSDNN: Double? = nil,
                    respiratoryRate: Double? = nil, oxygenSaturation: Double? = nil,
                    wristTemperature: Double? = nil, bodyTemperature: Double? = nil,
                    sleepHours: Double? = nil, bodyFatPercentage: Double? = nil,
                    steps: Double? = nil, relativeAmplitude: Double? = nil,
                    riseSeconds: Double? = nil, widthSeconds: Double? = nil,
                    adjacentSimilarity: Double? = nil,
                    questionnairePrimary: String? = nil) {
            self.rate = rate
            self.intervalCV = intervalCV
            self.restingHeartRate = restingHeartRate
            self.hrvSDNN = hrvSDNN
            self.respiratoryRate = respiratoryRate
            self.oxygenSaturation = oxygenSaturation
            self.wristTemperature = wristTemperature
            self.bodyTemperature = bodyTemperature
            self.sleepHours = sleepHours
            self.bodyFatPercentage = bodyFatPercentage
            self.steps = steps
            self.relativeAmplitude = relativeAmplitude
            self.riseSeconds = riseSeconds
            self.widthSeconds = widthSeconds
            self.adjacentSimilarity = adjacentSimilarity
            self.questionnairePrimary = questionnairePrimary
        }

        var availableCount: Int {
            [restingHeartRate, hrvSDNN, respiratoryRate, oxygenSaturation,
             wristTemperature, bodyTemperature, sleepHours,
             bodyFatPercentage, steps, relativeAmplitude, riseSeconds,
             widthSeconds, adjacentSimilarity].compactMap { $0 }.count
        }
    }

    public struct Score: Identifiable, Equatable, Sendable {
        public let name: String
        public let score: Double
        public let reasons: [String]
        public var id: String { name }
    }

    public struct Result: Equatable, Sendable {
        public let scores: [Score]
        public let confidenceText: String
        public var primary: Score { scores[0] }
        public var secondary: Score? { scores.count > 1 ? scores[1] : nil }
        public var textLines: [String] {
            var lines = ["把脉体质倾向 · 直接推测（脉象与手表实测启发式，非国标判定、非诊断）"]
            lines.append("本次把脉推测：" + primary.name + "倾向（" + Self.fmt(primary.score) + " 分）")
            if let secondary {
                lines.append("次倾向：" + secondary.name + "（" + Self.fmt(secondary.score) + " 分）")
            }
            for item in scores {
                lines.append(item.name + "：" + Self.fmt(item.score) + " 分")
            }
            if !primary.reasons.isEmpty {
                lines.append("主要依据：" + primary.reasons.joined(separator: "；"))
            }
            lines.append(confidenceText)
            lines.append("问卷（GB/T 46939-2025）可作校准；倾向会随每次实测变化，长期多次把脉取常见倾向更可靠。")
            return lines
        }
        static func fmt(_ value: Double) -> String {
            PulseConstitutionTendency.formatted(value, maximumFractionDigits: 0)
        }
    }

    public static func evaluate(_ inputs: Inputs) -> Result? {
        guard inputs.rate.isFinite, (35...180).contains(inputs.rate),
              inputs.intervalCV.isFinite, inputs.intervalCV >= 0 else { return nil }

        struct Acc { var score: Double; var reasons: [String] = [] }
        var acc: [String: Acc] = [
            "平和质": Acc(score: 30), "气虚质": Acc(score: 18),
            "阳虚质": Acc(score: 18), "阴虚质": Acc(score: 18),
            "痰湿质": Acc(score: 18), "湿热质": Acc(score: 18),
            "血瘀质": Acc(score: 18), "气郁质": Acc(score: 18),
            "特禀质": Acc(score: 8)
        ]
        func bump(_ name: String, _ points: Double, _ reason: String) {
            acc[name]?.score += points
            acc[name]?.reasons.append(reason)
        }
        func num(_ value: Double) -> String {
            PulseConstitutionTendency.formatted(value, maximumFractionDigits: 1)
        }

        let rate = inputs.rate
        let cv = inputs.intervalCV

        // Pulse rate: slow / moderate / fast.
        if rate < 58 {
            bump("阳虚质", 16, "脉率偏慢（" + num(rate) + " 次/分）")
            bump("气虚质", 8, "脉率偏慢")
            bump("痰湿质", 5, "脉率偏慢")
        } else if rate < 65 {
            bump("阳虚质", 7, "脉率略慢（" + num(rate) + " 次/分）")
            bump("平和质", 6, "脉率在平稳区间")
        } else if rate <= 82 {
            bump("平和质", 14, "脉率平稳（" + num(rate) + " 次/分）")
        } else if rate <= 92 {
            bump("阴虚质", 13, "脉率偏快（" + num(rate) + " 次/分）")
            bump("气虚质", 9, "脉率偏快")
            bump("湿热质", 7, "脉率偏快")
        } else {
            bump("阴虚质", 20, "脉率明显偏快（" + num(rate) + " 次/分）")
            bump("湿热质", 12, "脉率明显偏快")
            bump("气虚质", 10, "脉率明显偏快")
        }

        // Rhythm regularity from accepted optical intervals.
        if cv <= 0.05 {
            bump("平和质", 12, "节律规整（峰间距变异 " + num(cv * 100) + "%）")
        } else if cv <= 0.09 {
            bump("平和质", 4, "节律基本规整")
            bump("气郁质", 5, "节律略有波动")
        } else {
            bump("血瘀质", 13, "节律波动较大（峰间距变异 " + num(cv * 100) + "%）")
            bump("气郁质", 11, "节律波动较大")
            bump("气虚质", 6, "节律波动较大")
        }

        if let resting = inputs.restingHeartRate, resting.isFinite, resting > 0 {
            if resting >= 78 {
                bump("气虚质", 11, "静息心率偏高（" + num(resting) + " 次/分）")
                bump("阴虚质", 9, "静息心率偏高")
            } else if resting <= 55 {
                bump("阳虚质", 8, "静息心率偏低（" + num(resting) + " 次/分）")
            } else {
                bump("平和质", 8, "静息心率平稳（" + num(resting) + " 次/分）")
            }
            if rate - resting >= 18 {
                bump("气虚质", 7, "把脉脉率明显高于静息心率")
            }
        }

        if let hrv = inputs.hrvSDNN, hrv.isFinite, hrv > 0 {
            if hrv < 22 {
                bump("气郁质", 13, "HRV 偏低（SDNN " + num(hrv) + " 毫秒）")
                bump("气虚质", 11, "HRV 偏低")
                bump("阴虚质", 8, "HRV 偏低")
            } else if hrv < 35 {
                bump("气郁质", 6, "HRV 略低（SDNN " + num(hrv) + " 毫秒）")
                bump("气虚质", 5, "HRV 略低")
            } else {
                bump("平和质", 12, "HRV 较好（SDNN " + num(hrv) + " 毫秒）")
            }
        }

        if let resp = inputs.respiratoryRate, resp.isFinite, resp > 0 {
            if resp >= 19 {
                bump("湿热质", 9, "呼吸偏快（" + num(resp) + " 次/分）")
                bump("阴虚质", 7, "呼吸偏快")
                bump("气虚质", 6, "呼吸偏快")
            } else if resp <= 13 {
                bump("阳虚质", 5, "呼吸偏缓（" + num(resp) + " 次/分）")
            } else {
                bump("平和质", 5, "呼吸平稳")
            }
        }

        if let spo2 = inputs.oxygenSaturation, spo2.isFinite, spo2 > 0 {
            if spo2 < 95 {
                bump("痰湿质", 11, "血氧偏低（" + num(spo2) + "%）")
                bump("气虚质", 8, "血氧偏低")
            } else {
                bump("平和质", 6, "血氧充足（" + num(spo2) + "%）")
            }
        }

        let temperature = inputs.bodyTemperature ?? inputs.wristTemperature
        if let temp = temperature, temp.isFinite, temp > 30 {
            if temp >= 37.0 {
                bump("湿热质", 11, "体温偏高（" + num(temp) + "°C）")
                bump("阴虚质", 9, "体温偏高")
            } else if temp < 36.2 {
                bump("阳虚质", 12, "体温偏低（" + num(temp) + "°C）")
            } else {
                bump("平和质", 5, "体温平稳")
            }
        }

        if let sleep = inputs.sleepHours, sleep.isFinite, sleep > 0 {
            if sleep < 6 {
                bump("气郁质", 11, "最近睡眠偏短（" + num(sleep) + " 小时）")
                bump("阴虚质", 9, "最近睡眠偏短")
                bump("气虚质", 7, "最近睡眠偏短")
            } else if sleep < 7 {
                bump("气郁质", 5, "最近睡眠略短（" + num(sleep) + " 小时）")
            } else {
                bump("平和质", 9, "最近睡眠充足（" + num(sleep) + " 小时）")
            }
        }

        if let fat = inputs.bodyFatPercentage, fat.isFinite, fat > 0 {
            if fat >= 32 {
                bump("痰湿质", 16, "体脂率偏高（" + num(fat) + "%）")
                bump("湿热质", 8, "体脂率偏高")
            } else if fat >= 27 {
                bump("痰湿质", 9, "体脂率略高（" + num(fat) + "%）")
            }
        }

        if let steps = inputs.steps, steps.isFinite, steps >= 0 {
            if steps < 3000 {
                bump("痰湿质", 6, "当日活动偏少")
                bump("气虚质", 5, "当日活动偏少")
            } else if steps >= 8000 {
                bump("平和质", 6, "当日活动充足")
            }
        }

        // Waveform shape (optical geometry, relative values only).
        if let amplitude = inputs.relativeAmplitude, amplitude.isFinite, amplitude > 0 {
            if amplitude < 0.008 {
                bump("气虚质", 14, "波形振幅偏弱")
                bump("阳虚质", 12, "波形振幅偏弱")
            } else if amplitude > 0.03 {
                bump("平和质", 7, "波形振幅充实")
                bump("湿热质", 5, "波形振幅偏强")
            } else {
                bump("平和质", 5, "波形振幅适中")
            }
        }
        if let rise = inputs.riseSeconds, rise.isFinite, rise > 0 {
            if rise >= 0.22 {
                bump("阳虚质", 13, "波形升支偏缓（" + num(rise) + " 秒）")
                bump("痰湿质", 11, "波形升支偏缓")
            } else if rise <= 0.10 {
                bump("阴虚质", 8, "波形升支偏快（" + num(rise) + " 秒）")
                bump("湿热质", 6, "波形升支偏快")
            }
        }
        if let width = inputs.widthSeconds, width.isFinite, width > 0 {
            if width >= 0.34 {
                bump("痰湿质", 13, "波形偏宽（" + num(width) + " 秒）")
            } else if width <= 0.16 {
                bump("血瘀质", 8, "波形偏窄（" + num(width) + " 秒）")
                bump("阴虚质", 5, "波形偏窄")
            }
        }
        if let similarity = inputs.adjacentSimilarity, similarity.isFinite {
            if similarity >= 0.92 {
                bump("平和质", 8, "相邻波形一致性高")
            } else if similarity < 0.78 {
                bump("气郁质", 8, "相邻波形一致性偏低")
                bump("血瘀质", 6, "相邻波形一致性偏低")
            }
        }
        if let primary = inputs.questionnairePrimary, acc[primary] != nil {
            bump(primary, 12, "既往国标问卷校准（" + primary + "）")
        }

        // 特禀质 depends on allergy history, which no sensor here measures:
        // keep it capped and say so instead of inventing a signal.
        let teBingScore = acc["特禀质"]?.score ?? 8
        acc["特禀质"]?.score = min(teBingScore, 25)
        acc["特禀质"]?.reasons = ["需过敏史资料，传感器无法推测"]

        let scores = acc.map { name, value in
            Score(name: name, score: min(92, max(0, value.score)), reasons: value.reasons)
        }.sorted { $0.score > $1.score }

        let count = inputs.availableCount
        let confidence: String
        if count >= 5 {
            confidence = "依据本次脉象加 \(count) 项手表实测，倾向可信度：中。"
        } else if count >= 2 {
            confidence = "依据本次脉象加 \(count) 项手表实测，倾向可信度：中低，补齐手表数据后更准。"
        } else {
            confidence = "仅依据本次脉象，倾向可信度：低，戴手表同步后再测更准。"
        }
        return Result(scores: scores, confidenceText: confidence)
    }

    /// Common primary tendency across recent pulse-only measurements.
    /// Returns nil with fewer than three usable measurements.
    public static func historySummary(_ measurements: [(rate: Double, intervalCV: Double)])
        -> (name: String, count: Int, total: Int)? {
        let primaries = measurements.compactMap {
            evaluate(.init(rate: $0.rate, intervalCV: $0.intervalCV))?.primary.name
        }
        guard primaries.count >= 3 else { return nil }
        var counts: [String: Int] = [:]
        for name in primaries { counts[name, default: 0] += 1 }
        guard let best = counts.max(by: { $0.value < $1.value }) else { return nil }
        return (best.key, best.value, primaries.count)
    }
}
