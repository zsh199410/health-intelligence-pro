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

    public struct Status: Equatable, Sendable {
        public let elapsedDays: Int
        public let remainingDays: Int
        public var isBaselineComplete: Bool { remainingDays == 0 }
        public var text: String {
            if isBaselineComplete {
                return "高血压通知基线约已积累满 30 天（估算），此后可能出现系统通知；无通知不等于血压正常。"
            }
            return "高血压通知基线积累中（估算第 \(elapsedDays) 天 / 约 30 天），约还需 \(remainingDays) 天佩戴积累后才可能出通知。"
        }
    }

    public static func status(now: Date = Date(), enabled: Date = enabledDate,
                              calendar: Calendar = .current) -> Status {
        let start = calendar.startOfDay(for: enabled)
        let today = calendar.startOfDay(for: now)
        let elapsed = max(0, calendar.dateComponents([.day], from: start, to: today).day ?? 0)
        return Status(elapsedDays: min(elapsed, requiredDays),
                      remainingDays: max(0, requiredDays - elapsed))
    }
}
