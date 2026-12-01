import Foundation

/// One calendar day of sleep, grouped by wake date (the day the sleep ended),
/// matching the convention of `SleepTimingVariation`.
public struct SleepHistoryDay: Identifiable, Equatable, Sendable {
    public var id: Date { date }
    /// Start of the calendar day on which the sleep ended.
    public let date: Date
    public let asleepMinutes: Int
    public var hasRecord: Bool { asleepMinutes > 0 }
    /// Build 31: true when this day's total comes from anomalous data
    /// (a night spanning more than 24 hours, or a pre-cap total above
    /// the day's physical length). Anomalous days must be excluded from
    /// shortfall and health assessment, never read as real sleep.
    public let isAnomalous: Bool
    /// The day's total before the physical day-length cap, so the raw
    /// figure stays traceable even when the displayed total is capped.
    public let rawAsleepMinutes: Int

    public init(date: Date, asleepMinutes: Int, isAnomalous: Bool = false, rawAsleepMinutes: Int? = nil) {
        self.date = date
        self.asleepMinutes = asleepMinutes
        self.isAnomalous = isAnomalous
        self.rawAsleepMinutes = rawAsleepMinutes ?? asleepMinutes
    }
}

/// Daily sleep totals for the past `days` calendar days ending today.
/// Built on `SleepCalculator.segments`, so overlapping sources are
/// deduplicated with the same stage precedence as the latest-night summary.
/// Asleep stages are deep / REM / core / unspecified; awake minutes never
/// count as sleep.
///
/// Contract (complete wake-day, explicit; see `SleepHistoryTests`):
/// 1. A night is attributed as a whole to its wake date (the end date of
///    its last asleep segment): asleep segments less than 2 hours apart
///    belong to one night, matching `SleepSession`'s 2-hour gap. Nights
///    are grouped before any window clipping, so a night that starts
///    before the window still counts in full on its wake date when that
///    date is inside the window.
/// 2. Long anomalous data: a night whose total span exceeds 24 hours
///    cannot be one real night. Only its in-window portion counts (the
///    pure-window-clipping fallback for that case), so a 32-hour record
///    does not inflate a single day.
/// 3. Rounding is unified per night: the night's segment seconds are
///    summed first and rounded once to minutes, instead of rounding
///    each segment separately.
/// 4. Segments are clipped to `endingAt`, so future-dated samples
///    contribute nothing. A day with no asleep segment is reported with
///    0 minutes and `hasRecord == false`: missing data is never shown as
///    a night of zero sleep, and no value is interpolated across
///    missing days.
/// 5. A single day's total never exceeds that day's physical length in
///    minutes: 1440 on an ordinary day, 1380 on a spring-forward day and
///    1500 on a fall-back day. 1440 is not treated as a universal physical
///    day length. A night whose window-clipped total would push a day
///    beyond that is bounded; the excess is a data anomaly and is never
///    used as a health score.
/// 6. Anomalous days are flagged, not hidden: a day is anomalous when a
///    night spanning more than 24 hours contributes to it, or when its
///    pre-cap total exceeds the day's physical length. The flagged day
///    keeps its capped total and its pre-cap `rawAsleepMinutes` for
///    traceability, and callers must exclude it from shortfall and
///    health assessment.
public enum SleepHistory {
    public static func days(from intervals: [SleepInterval], days: Int = 7,
                            endingAt now: Date = Date(),
                            calendar: Calendar = .current) -> [SleepHistoryDay] {
        guard days > 0 else { return [] }
        let today = calendar.startOfDay(for: now)
        guard let windowStart = calendar.date(byAdding: .day, value: -(days - 1), to: today) else { return [] }
        var totals: [Date: Int] = [:]
        // Group into nights BEFORE any window clipping (contract 1), so
        // the pre-window part of a night ending inside the window is kept.
        // Only the end is clipped here, at `endingAt` (contract 4).
        var segments: [(start: Date, end: Date)] = []
        for segment in SleepCalculator.segments(intervals) {
            guard segment.stage != .awake else { continue }
            let end = min(segment.end, now)
            guard end > segment.start else { continue }
            segments.append((start: segment.start, end: end))
        }
        let twoHours: TimeInterval = 2 * 60 * 60
        let maxNightSpan: TimeInterval = 24 * 60 * 60
        var nightSegments: [(start: Date, end: Date)] = []
        var nightEnd: Date?
        var rawTotals: [Date: Int] = [:]
        var anomalousDays: Set<Date> = []
        func closeNight() {
            guard !nightSegments.isEmpty, let end = nightEnd,
                  let start = nightSegments.first?.start else { return }
            // Contract 6: a night spanning more than 24 hours is anomalous.
            let spanAnomalous = end.timeIntervalSince(start) > maxNightSpan
            let totalSeconds: TimeInterval
            if spanAnomalous {
                // Contract 2: anomalous long night, count only the
                // in-window portion.
                totalSeconds = nightSegments.reduce(0.0) {
                    $0 + max(0, $1.end.timeIntervalSince(max($1.start, windowStart)))
                }
            } else {
                totalSeconds = nightSegments.reduce(0.0) { $0 + $1.end.timeIntervalSince($1.start) }
            }
            // Contract 3: sum the night's seconds first, round once.
            let minutes = Int((totalSeconds / 60).rounded())
            if minutes > 0 {
                let day = calendar.startOfDay(for: end)
                // Contract 5: the cap is the day's own physical length
                // (DST-aware), not a universal 1440.
                let dayLength = Self.dayLengthMinutes(for: day, calendar: calendar)
                rawTotals[day, default: 0] += minutes
                if spanAnomalous || rawTotals[day, default: 0] > dayLength {
                    anomalousDays.insert(day)
                }
                totals[day, default: 0] = min(dayLength, totals[day, default: 0] + minutes)
            }
            nightSegments = []
            nightEnd = nil
        }
        for segment in segments.sorted(by: { $0.start < $1.start }) {
            if let currentNightEnd = nightEnd,
               segment.start > currentNightEnd,
               segment.start.timeIntervalSince(currentNightEnd) >= twoHours {
                closeNight()
            }
            nightSegments.append(segment)
            nightEnd = max(nightEnd ?? segment.end, segment.end)
        }
        closeNight()
        return (0..<days).compactMap { offset in
            calendar.date(byAdding: .day, value: offset, to: windowStart)
                .map { SleepHistoryDay(date: $0, asleepMinutes: totals[$0] ?? 0,
                                      isAnomalous: anomalousDays.contains($0),
                                      rawAsleepMinutes: rawTotals[$0] ?? 0) }
        }
    }

    /// Physical minutes in the calendar day starting at `day`: 1440 on
    /// an ordinary day, 1380 on a spring-forward day, 1500 on a
    /// fall-back day. Never assume 1440.
    static func dayLengthMinutes(for day: Date, calendar: Calendar) -> Int {
        guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { return 1440 }
        return Int(next.timeIntervalSince(day) / 60)
    }
}
