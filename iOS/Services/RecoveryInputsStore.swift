import Foundation
import Combine
import HealthCore


/// User-entered recovery inputs, stored locally only (never written to
/// HealthKit, never uploaded): personal sleep target, daily energy and
/// fatigue ratings (0-10), and per-workout session-RPE ratings (0-10).
/// Ratings are the user's own reports. Nothing is imputed from HRV,
/// heart rate, or any physiological signal.
/// Build 28 P1-5: per-day delete, clear-all, temp-file save with re-read
/// validation, .bak kept, .bak fallback on load, and PrivateRecovery
/// excluded from backup. Day keys stay yyyy-MM-dd calendar-date strings.
/// Build 30: atomic replace + explicit recovery contract (GPT 7295105426).
/// The .bak copy always mirrors the last successfully persisted state, so
/// a deleted rating can never be resurrected from backup. `load()` falls
/// back to .bak only when the main file is missing or undecodable, and
/// writes the restored state back to the main file. A crash between the
/// atomic main-file replace and the .bak refresh leaves .bak one
/// generation stale; only a second, independent main-file corruption
/// afterwards could resurrect that one generation.
@MainActor
final class RecoveryInputsStore: ObservableObject {
    struct Rating: Codable, Equatable {
        var value: Double
        var recordedAt: Date
    }

    /// Build 30: per-workout RPE rating with an optional entry timestamp.
    /// Legacy files stored `[String: Double]` (no date); those values decode
    /// with `recordedAt == nil` and are shown as "录入时间未记录". The
    /// upgrade time and the workout end time are never used as the entry
    /// time. `recordedAt` is set to the save time and only changes when a
    /// save succeeds (see `persist()` rollback).
    struct WorkoutExertionRating: Codable, Equatable {
        var value: Double
        var recordedAt: Date?

        init(value: Double, recordedAt: Date?) {
            self.value = value
            self.recordedAt = recordedAt
        }

        init(from decoder: Decoder) throws {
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

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(value, forKey: .value)
            try container.encodeIfPresent(recordedAt, forKey: .recordedAt)
        }

        private enum CodingKeys: String, CodingKey {
            case value, recordedAt
        }
    }


    struct Saved: Codable, Equatable {
        var sleepTargetMinutes: Double?
        var energyRatings: [String: Rating] = [:]
        var fatigueRatings: [String: Rating] = [:]
        // Build 30: per-UUID optional entry timestamp. Files saved before
        // Build 30 decode the bare numbers with `recordedAt == nil`.
        var workoutExertion: [String: WorkoutExertionRating] = [:]
        // Build 28 P0-1: explicit coverage verification (no inference).
        // A date key is present only when the user explicitly verified that
        // day's sleep / activity coverage. Absence means "not verified",
        // never "complete". New keys default to empty, so files saved
        // before Build 28 still decode.
        var verifiedSleepDays: Set<String> = []
        var verifiedActivityDays: Set<String> = []

        // Build 30: a custom init(from:) suppresses the synthesized
        // memberwise initializer, so `Saved()` needs an explicit init
        // (this was the #308 build failure: "missing argument for
        // parameter 'from' in call" at `@Published var saved = Saved()`).
        init(sleepTargetMinutes: Double? = nil,
             energyRatings: [String: Rating] = [:],
             fatigueRatings: [String: Rating] = [:],
             workoutExertion: [String: WorkoutExertionRating] = [:],
             verifiedSleepDays: Set<String> = [],
             verifiedActivityDays: Set<String> = []) {
            self.sleepTargetMinutes = sleepTargetMinutes
            self.energyRatings = energyRatings
            self.fatigueRatings = fatigueRatings
            self.workoutExertion = workoutExertion
            self.verifiedSleepDays = verifiedSleepDays
            self.verifiedActivityDays = verifiedActivityDays
        }

        // Build 30: explicit decode so files saved before a key existed
        // (e.g. pre-Build-28 verification sets, pre-Build-30 workout
        // timestamps) still decode with safe defaults.
        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            self.sleepTargetMinutes = try container.decodeIfPresent(Double.self, forKey: .sleepTargetMinutes)
            self.energyRatings = try container.decodeIfPresent([String: Rating].self, forKey: .energyRatings) ?? [:]
            self.fatigueRatings = try container.decodeIfPresent([String: Rating].self, forKey: .fatigueRatings) ?? [:]
            self.workoutExertion = try container.decodeIfPresent([String: WorkoutExertionRating].self, forKey: .workoutExertion) ?? [:]
            self.verifiedSleepDays = try container.decodeIfPresent(Set<String>.self, forKey: .verifiedSleepDays) ?? []
            self.verifiedActivityDays = try container.decodeIfPresent(Set<String>.self, forKey: .verifiedActivityDays) ?? []
        }
    }


    @Published private(set) var saved = Saved()
    @Published var errorMessage: String?


    /// Last copy written to disk successfully; persist() rolls the
    /// in-memory state back to this copy when a save fails.
    private var lastPersistedSaved: Saved?


    private var fileURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PrivateRecovery", isDirectory: true)
            .appendingPathComponent("inputs.json")
    }


    private var directoryURL: URL { fileURL.deletingLastPathComponent() }
    private var backupURL: URL { fileURL.appendingPathExtension("bak") }
    private var tempURL: URL { fileURL.appendingPathExtension("tmp") }


    init() {
        if !ensurePrivateDirectory() {
            errorMessage = "本地恢复记录备份排除设置未生效"
        }
        load()
    }


    var sleepTargetMinutes: Double? { saved.sleepTargetMinutes }


    /// Sleep target in minutes, 4-12 hours. Nil means the user has not
    /// set a target; shortfall is not computed until one is set.
    func setSleepTarget(minutes: Double?) {
        if let minutes {
            guard (240...720).contains(minutes) else { return }
            saved.sleepTargetMinutes = minutes
        } else {
            saved.sleepTargetMinutes = nil
        }
        persist()
    }


    func rateEnergy(on date: Date, value: Double) {
        guard (0...10).contains(value) else { return }
        saved.energyRatings[Self.dayKey(for: date)] = Rating(value: value, recordedAt: Date())
        persist()
    }


    func rateFatigue(on date: Date, value: Double) {
        guard (0...10).contains(value) else { return }
        saved.fatigueRatings[Self.dayKey(for: date)] = Rating(value: value, recordedAt: Date())
        persist()
    }


    func energy(on date: Date) -> Double? { saved.energyRatings[Self.dayKey(for: date)]?.value }
    func fatigue(on date: Date) -> Double? { saved.fatigueRatings[Self.dayKey(for: date)]?.value }

    /// Build 30: the real entry time of today's rating (Rating.recordedAt),
    /// never the page refresh time. Nil when that day has no rating.
    func energyRecordedAt(on date: Date) -> Date? { saved.energyRatings[Self.dayKey(for: date)]?.recordedAt }
    func fatigueRecordedAt(on date: Date) -> Date? { saved.fatigueRatings[Self.dayKey(for: date)]?.recordedAt }


    /// Build 28 P1-5: delete one day's energy rating. The day is the
    /// yyyy-MM-dd key, so only that calendar date is removed.
    func deleteEnergy(on date: Date) {
        saved.energyRatings.removeValue(forKey: Self.dayKey(for: date))
        persist()
    }


    /// Build 28 P1-5: delete one day's fatigue rating.
    func deleteFatigue(on date: Date) {
        saved.fatigueRatings.removeValue(forKey: Self.dayKey(for: date))
        persist()
    }


    /// Build 30: rating a workout records the entry time (the save time).
    /// The time only changes when the save succeeds: `persist()` rolls the
    /// in-memory state back on failure. Clearing removes the timestamp
    /// together with the rating.
    func rateWorkout(id: UUID, exertion: Double?) {
        if let exertion {
            guard (0...10).contains(exertion) else { return }
            saved.workoutExertion[id.uuidString] = WorkoutExertionRating(value: exertion, recordedAt: Date())
        } else {
            saved.workoutExertion.removeValue(forKey: id.uuidString)
        }
        persist()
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
    func clearAllSelfRatings() {
        saved.energyRatings.removeAll()
        saved.fatigueRatings.removeAll()
        saved.workoutExertion.removeAll()
        persist()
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
    func verifySleep(on date: Date) {
        saved.verifiedSleepDays.insert(Self.dayKey(for: date))
        persist()
    }


    func unverifySleep(on date: Date) {
        saved.verifiedSleepDays.remove(Self.dayKey(for: date))
        persist()
    }


    func isSleepVerified(on date: Date) -> Bool {
        saved.verifiedSleepDays.contains(Self.dayKey(for: date))
    }


    func verifyActivity(on date: Date) {
        saved.verifiedActivityDays.insert(Self.dayKey(for: date))
        persist()
    }


    func unverifyActivity(on date: Date) {
        saved.verifiedActivityDays.remove(Self.dayKey(for: date))
        persist()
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


    private func load() {
        // Build 30: the main file may be missing after a crash mid-replace;
        // in that case the .bak copy (the last successfully persisted state)
        // is the recovery source, not a silent empty state.
        if let data = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(Saved.self, from: data) {
            saved = decoded
            lastPersistedSaved = decoded
            return
        }
        // Build 30: fall back to the .bak copy kept by persist(). Because
        // persist() refreshes .bak to the just-persisted state, this copy
        // can never resurrect a rating deleted by a completed clear.
        if let backupData = try? Data(contentsOf: backupURL),
           let restored = try? JSONDecoder().decode(Saved.self, from: backupData) {
            saved = restored
            lastPersistedSaved = restored
            // Self-heal: write the restored state back to the main file so
            // the next launch does not depend on the backup again. A failure
            // here only leaves its own error message; the restored state stays.
            persist()
            if errorMessage == nil {
                errorMessage = "本地恢复记录已从备份恢复"
            }
        } else if FileManager.default.fileExists(atPath: fileURL.path) {
            errorMessage = "本地恢复记录读取失败"
        }
        // No main file and no usable backup: first launch, or a state with
        // nothing ever saved. Keep the empty default, no error.
    }


    /// Build 28 P1-5: make the PrivateRecovery directory excluded from
    /// backup. Self-ratings stay on this device only.
    /// Build 30: verify the exclusion by reading it back (GPT 7295105426)
    /// and return whether it is actually in effect. The ratings are still
    /// saved locally when verification fails; only the backup exclusion is
    /// unverified.
    private func ensurePrivateDirectory() -> Bool {
        try? FileManager.default.createDirectory(at: directoryURL,
                                                 withIntermediateDirectories: true)
        var url = directoryURL
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
        return (try? url.resourceValues(forKeys: [.isExcludedFromBackupKey]))?.isExcludedFromBackup == true
    }


    private func persist() {
        let previous = lastPersistedSaved ?? Saved()
        do {
            let backupVerified = ensurePrivateDirectory()
            let data = try JSONEncoder().encode(saved)
            try data.write(to: tempURL, options: [.completeFileProtection])
            // Validate by reading the temp file back before replacing.
            let roundTripped = try JSONDecoder().decode(Saved.self, from: Data(contentsOf: tempURL))
            guard roundTripped == saved else {
                throw NSError(domain: "RecoveryInputsStore", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: "校验重读与待保存内容不一致"])
            }
            // Build 30: atomically replace the main file. The old
            // move-main-to-.bak-then-move-temp-to-main sequence was not
            // atomic: a crash between the two moves lost the main file.
            if FileManager.default.fileExists(atPath: fileURL.path) {
                try FileManager.default.replaceItemAt(fileURL, withItemAt: tempURL)
            } else {
                try FileManager.default.moveItem(at: tempURL, to: fileURL)
            }
            lastPersistedSaved = saved
            errorMessage = backupVerified ? nil : "本地恢复记录备份排除设置未生效"
            // Build 30: refresh the backup to the just-persisted state, so
            // it can never resurrect a rating deleted by a completed clear.
            // Best effort: the main file is already correct; a failure here
            // only leaves .bak one generation stale until the next persist.
            if FileManager.default.fileExists(atPath: backupURL.path) {
                try? FileManager.default.removeItem(at: backupURL)
            }
            try? FileManager.default.copyItem(at: fileURL, to: backupURL)
        } catch {
            // Build 28 P1-5: roll back in-memory state to the last saved
            // copy; the .bak file remains for the next load().
            try? FileManager.default.removeItem(at: tempURL)
            saved = previous
            errorMessage = "本地恢复记录保存失败：\(error.localizedDescription)"
        }
    }
}
