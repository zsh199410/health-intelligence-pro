import Foundation

/// Groups sleep intervals by gaps between the end of one session and the next sample.
public enum SleepSession {
    public struct Session: Equatable, Sendable {
        public let intervals: [SleepInterval]
        public let window: ClosedRange<Date>
        /// Asleep minutes (deep + REM + core + unspecified), same accounting
        /// as SleepCalculator; awake time inside the window is excluded.
        public let asleepMinutes: Int
    }

    /// Main night sleep plus an optional later nap. A daytime nap must never
    /// replace the night as the headline sleep number (P0-3 F2).
    public struct MainSleep: Equatable, Sendable {
        public let main: Session
        public let nap: Session?
    }

    /// All sessions in chronological order, split where the gap between one
    /// session's end and the next sample reaches `maxGap`.
    public static func sessions(
        from intervals: [SleepInterval],
        maxGap: TimeInterval = 2 * 3600
    ) -> [Session] {
        let sorted = intervals.filter { $0.end > $0.start }.sorted { $0.start < $1.start }
        guard let first = sorted.first else { return [] }
        var groups: [[SleepInterval]] = []
        var current: [SleepInterval] = [first]
        var sessionEnd = first.end
        for interval in sorted.dropFirst() {
            if interval.start > sessionEnd && interval.start.timeIntervalSince(sessionEnd) >= maxGap {
                groups.append(current)
                current = [interval]
                sessionEnd = interval.end
            } else {
                current.append(interval)
                sessionEnd = max(sessionEnd, interval.end)
            }
        }
        groups.append(current)
        return groups.map { group in
            let end = group.map(\.end).max() ?? group[0].end
            return Session(
                intervals: group,
                window: group[0].start...end,
                asleepMinutes: SleepCalculator.summarize(group).totalAsleepMinutes)
        }
    }

    public static func window(from intervals: [SleepInterval], maxGap: TimeInterval = 2 * 3600) -> ClosedRange<Date>? {
        latest(from: intervals, maxGap: maxGap)?.window
    }

    /// Returns the most recent session's samples and full time range.
    /// Kept for callers that truly want the latest fragment; headline sleep
    /// numbers should use `mainSleep` so a nap cannot displace the night.
    public static func latest(
        from intervals: [SleepInterval],
        maxGap: TimeInterval = 2 * 3600
    ) -> (intervals: [SleepInterval], window: ClosedRange<Date>)? {
        guard let last = sessions(from: intervals, maxGap: maxGap).last else { return nil }
        return (last.intervals, last.window)
    }

    /// Picks the main night sleep: among sessions with at least
    /// `minimumMainMinutes` asleep, the longest session on the most recent
    /// wake date that has such a session. A later, shorter session starting
    /// at or after 11:00 local time is reported separately as a nap.
    /// With no qualifying night session, falls back to the latest session
    /// (previous behaviour) and reports no nap.
    public static func mainSleep(
        from intervals: [SleepInterval],
        maxGap: TimeInterval = 2 * 3600,
        minimumMainMinutes: Int = 180,
        calendar: Calendar = .current
    ) -> MainSleep? {
        let all = sessions(from: intervals, maxGap: maxGap)
        guard let latest = all.last else { return nil }
        let candidates = all.filter { $0.asleepMinutes >= minimumMainMinutes }
        guard let mostRecentCandidate = candidates.last else {
            return MainSleep(main: latest, nap: nil)
        }
        let wakeDay = calendar.startOfDay(for: mostRecentCandidate.window.upperBound)
        let sameDay = candidates.filter {
            calendar.startOfDay(for: $0.window.upperBound) == wakeDay
        }
        let main = sameDay.max { $0.asleepMinutes < $1.asleepMinutes } ?? mostRecentCandidate
        let nap = all.last { session in
            session.window.lowerBound > main.window.upperBound
                && session.asleepMinutes < main.asleepMinutes
                && calendar.component(.hour, from: session.window.lowerBound) >= 11
        }
        return MainSleep(main: main, nap: nap)
    }
}
