import Foundation
import Combine
import HealthCore


/// User-entered recovery inputs, stored locally only (never written to
/// HealthKit, never uploaded): personal sleep target, daily energy and
/// fatigue ratings (0–10), and per-workout session-RPE ratings (0–10).
/// Ratings are the user's own reports. Nothing is imputed from HRV,
/// heart rate, or any physiological signal.
///
/// Persistence (Build 31, GPT 7301487284) is owned by HealthCore's
/// `RecoveryRecordStore`: a verifiable single-authoritative-state /
/// generation contract. The main file is the only authority; the .bak
/// mirror is refreshed and verified on every save but never auto-restored.
/// A backup refresh failure is reported explicitly through
/// `errorMessage` (the main file is already correct, so the new value
/// stays authoritative); a main-file save failure rolls the in-memory
/// state back to the last persisted copy. No absolute "never resurrects"
/// claim is made: the residual risk (a crash between the atomic main
/// replace and the .bak refresh leaving a one-generation-stale mirror)
/// is documented on `RecoveryRecordStore`, and the stale mirror is inert
/// because it is never read back.
/// Build 28 P1-5: per-day delete, clear-all, temp-file save with re-read
/// validation, .bak kept, PrivateRecovery excluded from backup. Day keys
/// stay yyyy-MM-dd calendar-date strings.
@MainActor
final class RecoveryInputsStore: ObservableObject {
    /// The persisted shape lives in HealthCore so the contract is
    /// unit-testable; this alias keeps the historical name in use here.
    typealias Saved = RecoveryInputsState

    @Published private(set) var saved = Saved()
    @Published var errorMessage: String?

    /// Last copy written to disk successfully; persist() rolls the
    /// in-memory state back to this copy when the main-file save fails.
    private var lastPersistedSaved: Saved?

    private var recordStore: RecoveryRecordStore

    private static var privateDirectoryURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PrivateRecovery", isDirectory: true)
    }

    init() {
        recordStore = RecoveryRecordStore(directory: Self.privateDirectoryURL)
        switch recordStore.load() {
        case .loaded(let state, _):
            saved = state
            lastPersistedSaved = state
        case .empty:
            break
        case .mainMissing(let backupPresent):
            // The backup is reported, never restored: silently bringing
            // back a stale copy could resurrect a deleted rating.
            if backupPresent {
                errorMessage = "本地恢复记录主文件缺失，备份副本未自动恢复"
            }
        case .locked:
            errorMessage = "设备已锁定，本地恢复记录暂时不可读"
        case .corrupted:
            errorMessage = "本地恢复记录已损坏"
        }
    }

    var sleepTargetMinutes: Double? { saved.sleepTargetMinutes }


    /// Sleep target in minutes, 4-12 hours. Nil means the user has not
    /// set a target; shortfall is not computed until one is set.
    /// Returns whether the new value is the authoritative saved value.
    @discardableResult
    func setSleepTarget(minutes: Double?) -> Bool {
        if let minutes {
            guard SleepTargetPolicy.validated(minutes) != nil else { return false }
            saved.sleepTargetMinutes = minutes
        } else {
            saved.sleepTargetMinutes = nil
        }
        return persist()
    }


    /// Returns whether the new rating is the authoritative saved value.
    /// On failure the in-memory state is rolled back and `errorMessage`
    /// is set; the caller re-reads the store instead of trusting a local
    /// optimistic value.
    @discardableResult
    func rateEnergy(on date: Date, value: Double) -> Bool {
        guard (0...10).contains(value) else { return false }
        saved.energyRatings[Self.dayKey(for: date)] = Saved.Rating(value: value, recordedAt: Date())
        return persist()
    }


    @discardableResult
    func rateFatigue(on date: Date, value: Double) -> Bool {
        guard (0...10).contains(value) else { return false }
        saved.fatigueRatings[Self.dayKey(for: date)] = Saved.Rating(value: value, recordedAt: Date())
        return persist()
    }


    func energy(on date: Date) -> Double? { saved.energyRatings[Self.dayKey(for: date)]?.value }
    func fatigue(on date: Date) -> Double? { saved.fatigueRatings[Self.dayKey(for: date)]?.value }

    /// Build 30: the real entry time of today's rating (Rating.recordedAt),
    /// never the page refresh time. Nil when that day has no rating.
    func energyRecordedAt(on date: Date) -> Date? { saved.energyRatings[Self.dayKey(for: date)]?.recordedAt }
    func fatigueRecordedAt(on date: Date) -> Date? { saved.fatigueRatings[Self.dayKey(for: date)]?.recordedAt }


    /// Build 28 P1-5: delete one day's energy rating. The day is the
    /// yyyy-MM-dd key, so only that calendar date is removed.
    @discardableResult
    func deleteEnergy(on date: Date) -> Bool {
        saved.energyRatings.removeValue(forKey: Self.dayKey(for: date))
        return persist()
    }


    /// Build 28 P1-5: delete one day's fatigue rating.
    @discardableResult
    func deleteFatigue(on date: Date) -> Bool {
        saved.fatigueRatings.removeValue(forKey: Self.dayKey(for: date))
        return persist()
    }


    /// Build 30: rating a workout records the entry time (the save time).
    /// The time only changes when the save succeeds: `persist()` rolls the
    /// in-memory state back on failure. Clearing removes the timestamp
    /// together with the rating.
    @discardableResult
    func rateWorkout(id: UUID, exertion: Double?) -> Bool {
        if let exertion {
            guard (0...10).contains(exertion) else { return false }
            saved.workoutExertion[id.uuidString] = Saved.WorkoutExertionRating(value: exertion, recordedAt: Date())
        } else {
            saved.workoutExertion.removeValue(forKey: id.uuidString)
        }
        return persist()
    }


    func exertion(for id: UUID) -> Double? { saved.workoutExertion[id.uuidString]?.value }

    /// Build 30: the entry time of a workout RPE rating. Nil for a rating
    /// saved before Build 30 (legacy `[String: Double]` files) and for an
    /// unrated workout; the view shows "录入时间未记录" for the former.
    func exertionRecordedAt(for id: UUID) -> Date? { saved.workoutExertion[id.uuidString]?.recordedAt }


    /// Build 28 P1-5: clear all self-ratings (energy, fatigue and
    /// workout RPE). Sleep target and explicit coverage verification are
    /// kept: they are a setting and a verification, not ratings. The UI
    /// asks for confirmation before calling this.
    @discardableResult
    func clearAllSelfRatings() -> Bool {
        saved.energyRatings.removeAll()
        saved.fatigueRatings.removeAll()
        saved.workoutExertion.removeAll()
        return persist()
    }


    /// Build 28 P1-5: whether any self-rating is stored.
    var hasAnySelfRating: Bool {
        !saved.energyRatings.isEmpty || !saved.fatigueRatings.isEmpty || !saved.workoutExertion.isEmpty
    }


    /// Coverage verification (Build 28 P0-1): only an explicit user
    /// verification confirms a day's sleep or activity coverage. A sleep
    /// interval, a workout, or a step count never confirms a day.
    /// Unverified days stay unconfirmed; a verified day with no
    /// workouts is a real rest day. Every change persists immediately.
    @discardableResult
    func verifySleep(on date: Date) -> Bool {
        saved.verifiedSleepDays.insert(Self.dayKey(for: date))
        return persist()
    }


    @discardableResult
    func unverifySleep(on date: Date) -> Bool {
        saved.verifiedSleepDays.remove(Self.dayKey(for: date))
        return persist()
    }


    func isSleepVerified(on date: Date) -> Bool {
        saved.verifiedSleepDays.contains(Self.dayKey(for: date))
    }


    @discardableResult
    func verifyActivity(on date: Date) -> Bool {
        saved.verifiedActivityDays.insert(Self.dayKey(for: date))
        return persist()
    }


    @discardableResult
    func unverifyActivity(on date: Date) -> Bool {
        saved.verifiedActivityDays.remove(Self.dayKey(for: date))
        return persist()
    }


    func isActivityVerified(on date: Date) -> Bool {
        saved.verifiedActivityDays.contains(Self.dayKey(for: date))
    }


    func energyPoints() -> [TrendPoint] {
        saved.energyRatings.values.map { TrendPoint(recordedAt: $0.recordedAt, value: $0.value) }
            .sorted { $0.recordedAt < $1.recordedAt }
    }


    func fatiguePoints() -> [TrendPoint] {
        saved.fatigueRatings.values.map { TrendPoint(recordedAt: $0.recordedAt, value: $0.value) }
            .sorted { $0.recordedAt < $1.recordedAt }
    }


    /// Build 28 P1-5: the day key is the yyyy-MM-dd calendar-date string
    /// in the current calendar at save time. It is stored as a string, so
    /// a later time-zone change does not move a rating to another date.
    static func dayKey(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }


    /// Persist the in-memory state through `RecoveryRecordStore`.
    /// Returns true when the main file holds the new state (the value is
    /// authoritative). A backup refresh failure still returns true — the
    /// main file is correct — but sets `errorMessage` explicitly instead
    /// of claiming success. A main-file failure returns false, rolls the
    /// in-memory state back to the last persisted copy, and sets
    /// `errorMessage`.
    @discardableResult
    private func persist() -> Bool {
        let previous = lastPersistedSaved ?? Saved()
        let result = recordStore.save(saved)
        if result.mainSaved {
            lastPersistedSaved = result.stampedState
            saved = result.stampedState
            errorMessage = result.backupIssue
            return true
        }
        saved = previous
        errorMessage = "本地恢复记录保存失败：\(result.failureReason ?? "未知原因")"
        return false
    }
}
