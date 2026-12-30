import Foundation

/// Build 84 线B：设置二期纯逻辑——目标自定义（本地）与单位偏好。
/// 目标只保存在本机（AppStorage），今日页习惯环读取同一组键；
/// 目标是日常参考、不是医嘱，调高调低都不代表身体好坏。
/// 单位偏好同样只存本机；换算函数供设置页预览与后续页面接入，
/// 未接入的页面仍按原单位显示，文案如实说明，不假装全应用已切换。
public struct CustomGoals: Equatable {
    public var sleepMinutes: Int
    public var steps: Int
    public var activeEnergyKcal: Int

    public static let defaultSleepMinutes = 480
    public static let defaultSteps = 8000
    public static let defaultActiveEnergyKcal = 400

    /// 合理范围钳制：防止误填 0 或极端值让进度环失去意义；
    /// 范围只是防误填，不是健康建议区间。
    public static let sleepRange = 240...720
    public static let stepsRange = 1000...30000
    public static let energyRange = 50...2000

    public init(sleepMinutes: Int = CustomGoals.defaultSleepMinutes,
                steps: Int = CustomGoals.defaultSteps,
                activeEnergyKcal: Int = CustomGoals.defaultActiveEnergyKcal) {
        self.sleepMinutes = Self.clamp(sleepMinutes, to: Self.sleepRange)
        self.steps = Self.clamp(steps, to: Self.stepsRange)
        self.activeEnergyKcal = Self.clamp(activeEnergyKcal, to: Self.energyRange)
    }

    public static func clamp(_ value: Int, to range: ClosedRange<Int>) -> Int {
        min(range.upperBound, max(range.lowerBound, value))
    }

    public var isDefault: Bool {
        sleepMinutes == Self.defaultSleepMinutes
            && steps == Self.defaultSteps
            && activeEnergyKcal == Self.defaultActiveEnergyKcal
    }

    public var sleepText: String {
        let hours = sleepMinutes / 60
        let minutes = sleepMinutes % 60
        if minutes == 0 { return "\(hours) 小时" }
        return "\(hours) 小时 \(minutes) 分钟"
    }

    public var summaryText: String {
        let base = "当前目标：睡眠 \(sleepText)、步数 \(steps) 步、活动能量 \(activeEnergyKcal) 千卡。"
        if isDefault {
            return base + "这是应用的默认参考目标；改动只保存在本机，今日页习惯环会按新目标计算。目标是日常参考、不是医嘱。"
        }
        return base + "已按你的设置保存（只存本机），今日页习惯环按此计算；目标是日常参考、不是医嘱，调高调低都不代表身体好坏。"
    }
}

/// 单位偏好：距离（公里/英里）、体重（公斤/磅）、温度（摄氏/华氏）。
public enum DistanceUnit: String, CaseIterable, Equatable {
    case kilometer
    case mile
    public var title: String { self == .kilometer ? "公里" : "英里" }
}

public enum WeightUnit: String, CaseIterable, Equatable {
    case kilogram
    case pound
    public var title: String { self == .kilogram ? "公斤" : "磅" }
}

public enum TemperatureUnit: String, CaseIterable, Equatable {
    case celsius
    case fahrenheit
    public var title: String { self == .celsius ? "摄氏度" : "华氏度" }
}

public struct UnitPreferences: Equatable {
    public var distance: DistanceUnit
    public var weight: WeightUnit
    public var temperature: TemperatureUnit

    public init(distance: DistanceUnit = .kilometer,
                weight: WeightUnit = .kilogram,
                temperature: TemperatureUnit = .celsius) {
        self.distance = distance
        self.weight = weight
        self.temperature = temperature
    }

    public var isMetricDefault: Bool {
        distance == .kilometer && weight == .kilogram && temperature == .celsius
    }

    /// 公里 → 偏好单位数值。
    public func distanceValue(kilometers: Double) -> Double {
        distance == .kilometer ? kilometers : kilometers * 0.621371
    }

    /// 公斤 → 偏好单位数值。
    public func weightValue(kilograms: Double) -> Double {
        weight == .kilogram ? kilograms : kilograms * 2.20462
    }

    /// 摄氏 → 偏好单位数值。
    public func temperatureValue(celsius: Double) -> Double {
        temperature == .celsius ? celsius : celsius * 9 / 5 + 32
    }

    private func oneDecimal(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        if rounded == rounded.rounded() { return "\(Int(rounded))" }
        return "\(rounded)"
    }

    /// 设置页预览：用固定示例值展示换算结果，明示是示例不是你的数据。
    public var previewText: String {
        "示例换算（不是你的数据）：5 公里 = \(oneDecimal(distanceValue(kilometers: 5))) \(distance.title)；"
            + "60 公斤 = \(oneDecimal(weightValue(kilograms: 60))) \(weight.title)；"
            + "36.5 摄氏度 = \(oneDecimal(temperatureValue(celsius: 36.5))) \(temperature.title)。"
    }

    public var summaryText: String {
        if isMetricDefault {
            return "当前为公制（公里、公斤、摄氏度）。偏好只保存在本机；尚未接入单位偏好的页面仍按原单位显示。"
        }
        return "当前偏好：距离用\(distance.title)、体重用\(weight.title)、温度用\(temperature.title)，只保存在本机；尚未接入单位偏好的页面仍按原单位显示，不会悄悄改数值。"
    }
}
