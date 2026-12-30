import Foundation

/// Latest pulse result shared from iPhone to the Watch app through
/// WatchConnectivity applicationContext. Pure encode/decode so both sides
/// and tests share one contract. Contains only the user's own latest
/// measurement summary, sent between the user's paired devices.
public struct WatchPulseSync: Equatable, Sendable {
    public let rate: Double
    public let tendency: String?
    public let date: Date

    public init?(rate: Double, tendency: String?, date: Date) {
        guard rate.isFinite, (35...180).contains(rate),
              date.timeIntervalSince1970.isFinite else { return nil }
        self.rate = rate
        self.tendency = tendency.flatMap { $0.isEmpty ? nil : $0 }
        self.date = date
    }

    public var applicationContext: [String: Any] {
        var context: [String: Any] = [
            "pulseRate": rate,
            "pulseDate": date.timeIntervalSince1970
        ]
        if let tendency { context["pulseTendency"] = tendency }
        return context
    }

    public init?(applicationContext: [String: Any]) {
        guard let rate = applicationContext["pulseRate"] as? Double,
              let stamp = applicationContext["pulseDate"] as? Double else { return nil }
        self.init(rate: rate,
                  tendency: applicationContext["pulseTendency"] as? String,
                  date: Date(timeIntervalSince1970: stamp))
    }
}

/// Apple Watch hypertension notifications need roughly 30 days of baseline
/// wear after the feature is turned on. HealthKit exposes no baseline
/// progress, so this is an estimate from the known enable date only.
public enum HypertensionBaseline {
    public static let requiredDays = 30
    /// Enabled by the owner on 2026-11-16 (Asia/Shanghai).
    public static let enabledDate: Date = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai") ?? .current
        return calendar.date(from: DateComponents(year: 2026, month: 11, day: 16)) ?? Date()
    }()

    public enum Phase: Equatable, Sendable {
        case accumulating
        case complete
        case established
    }

    public struct Status: Equatable, Sendable {
        public let elapsedDays: Int
        public let remainingDays: Int
        /// Uncapped days since enablement, for phase wording only.
        public let totalElapsedDays: Int
        public var isBaselineComplete: Bool { remainingDays == 0 }
        public var phase: Phase {
            if remainingDays > 0 { return .accumulating }
            return totalElapsedDays >= requiredDays + 30 ? .established : .complete
        }
        public var headline: String {
            switch phase {
            case .accumulating: return "攒基线中（估算第 \(elapsedDays) 天 / 约 30 天）"
            case .complete: return "已满约 30 天，手表可能开始出高血压通知"
            case .established: return "基线期已过，高血压通知由手表系统决定"
            }
        }
        public var detailText: String {
            switch phase {
            case .accumulating:
                return "约还需 \(remainingDays) 天佩戴积累后才可能出通知；这段时间没有通知是正常的，不代表血压情况。"
            case .complete:
                return "此后手表可能出现系统高血压通知；有没有通知、无通知都不等于血压正常或异常，本 App 不做检测。"
            case .established:
                return "是否通知、何时通知都以手表系统为准；无通知不等于血压正常，本 App 不冒充检测，也不读通知结果。"
            }
        }
        public var text: String { headline + "。" + detailText }
    }

    public static func status(now: Date = Date(), enabled: Date = enabledDate,
                              calendar: Calendar = .current) -> Status {
        let start = calendar.startOfDay(for: enabled)
        let today = calendar.startOfDay(for: now)
        let elapsed = max(0, calendar.dateComponents([.day], from: start, to: today).day ?? 0)
        return Status(elapsedDays: min(elapsed, requiredDays),
                      remainingDays: max(0, requiredDays - elapsed),
                      totalElapsedDays: elapsed)
    }
}
