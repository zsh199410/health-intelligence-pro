import Foundation

/// The user's locally stored recovery inputs: personal sleep target, daily
/// energy and fatigue ratings (0–10), and per-workout session-RPE ratings
/// (0–10). Ratings are the user's own reports. Nothing is imputed from
/// HRV, heart rate, or any physiological signal.
///
/// Build 31: moved from `RecoveryInputsStore.Saved` (iOS) into HealthCore so
/// the persistence contract is unit-testable (see `RecoveryRecordStore`).
/// The JSON keys are unchanged; `generation` is new and defaults to 0 for
/// files saved before Build 31.
///
/// Generation contract (GPT 7301487284): every successful persist stamps
/// `generation + 1`. The main file is the single authoritative state; the
/// .bak mirror is never auto-restored (see `RecoveryRecordStore.load`).
public struct RecoveryInputsState: Codable, Equatable, Sendable {
    public struct Rating: Codable, Equatable, Sendable {
        public var value: Double
        public var recordedAt: Date

        public init(value: Double, recordedAt: Date) {
            self.value = value
            self.recordedAt = recordedAt
        }
    }

    /// Per-workout RPE rating with an optional entry timestamp.
    /// Legacy files stored `[String: Double]` (no date); those values decode
    /// with `recordedAt == nil` and are shown as "录入时间未记录". The
    /// upgrade time and the workout end time are never used as the entry
    /// time. `recordedAt` is set to the save time and only changes when a
    /// save succeeds.
    public struct WorkoutExertionRating: Codable, Equatable, Sendable {
        public var value: Double
        public var recordedAt: Date?

        public init(value: Double, recordedAt: Date?) {
            self.value = value
            self.recordedAt = recordedAt
        }

        public init(from decoder: Decoder) throws {
            // Legacy form: a bare number, no timestamp.
            if let single = try? decoder.singleValueContainer(),
               let legacy = try? single.decode(Double.self) {
                self.value = legacy
                self.recordedAt = nil
                return
            }
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.value = try container.decode(Double.self, forKey: .value)
            self.recordedAt = try container.decodeIfPresent(Date.self, forKey: .recordedAt)
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(value, forKey: .value)
            try container.encodeIfPresent(recordedAt, forKey: .recordedAt)
        }

        private enum CodingKeys: String, CodingKey {
            case value, recordedAt
        }
    }

    /// Monotonic generation, stamped by `RecoveryRecordStore` on every
    /// successful persist. Files saved before Build 31 decode as 0.
    public var generation: Int
    public var sleepTargetMinutes: Double?
    public var energyRatings: [String: Rating]
    public var fatigueRatings: [String: Rating]
    // Build 30: per-UUID optional entry timestamp. Files saved before
    // Build 30 decode the bare numbers with `recordedAt == nil`.
    public var workoutExertion: [String: WorkoutExertionRating]
    // Build 28 P0-1: explicit coverage verification (no inference).
    // A date key is present only when the user explicitly verified that
    // day's sleep / activity coverage. Absence means "not verified",
    // never "complete". New keys default to empty, so files saved
    // before Build 28 still decode.
    public var verifiedSleepDays: Set<String>
    public var verifiedActivityDays: Set<String>

    public init(generation: Int = 0,
                sleepTargetMinutes: Double? = nil,
                energyRatings: [String: Rating] = [:],
                fatigueRatings: [String: Rating] = [:],
                workoutExertion: [String: WorkoutExertionRating] = [:],
                verifiedSleepDays: Set<String> = [],
                verifiedActivityDays: Set<String> = []) {
        self.generation = generation
        self.sleepTargetMinutes = sleepTargetMinutes
        self.energyRatings = energyRatings
        self.fatigueRatings = fatigueRatings
        self.workoutExertion = workoutExertion
        self.verifiedSleepDays = verifiedSleepDays
        self.verifiedActivityDays = verifiedActivityDays
    }

    // Explicit decode so files saved before a key existed (e.g.
    // pre-Build-28 verification sets, pre-Build-30 workout timestamps,
    // pre-Build-31 generation) still decode with safe defaults.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.generation = try container.decodeIfPresent(Int.self, forKey: .generation) ?? 0
        self.sleepTargetMinutes = try container.decodeIfPresent(Double.self, forKey: .sleepTargetMinutes)
        self.energyRatings = try container.decodeIfPresent([String: Rating].self, forKey: .energyRatings) ?? [:]
        self.fatigueRatings = try container.decodeIfPresent([String: Rating].self, forKey: .fatigueRatings) ?? [:]
        self.workoutExertion = try container.decodeIfPresent([String: WorkoutExertionRating].self, forKey: .workoutExertion) ?? [:]
        self.verifiedSleepDays = try container.decodeIfPresent(Set<String>.self, forKey: .verifiedSleepDays) ?? []
        self.verifiedActivityDays = try container.decodeIfPresent(Set<String>.self, forKey: .verifiedActivityDays) ?? []
    }

    private enum CodingKeys: String, CodingKey {
        case generation, sleepTargetMinutes, energyRatings, fatigueRatings,
             workoutExertion, verifiedSleepDays, verifiedActivityDays
    }
}
