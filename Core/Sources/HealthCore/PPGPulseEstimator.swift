import Foundation

/// Experimental interval estimation from a brief, stationary fingertip recording.
/// Thresholds select analyzable recordings and require paired device validation.
public enum PPGPulseEstimator {
    public struct Estimate {
        public let beatsPerMinute: Double
        public let intervals: [TimeInterval]
    }

    /// Outcome plus desensitized review fields. A nil estimate always carries
    /// a stable reason code; peak/interval statistics describe the best stable
    /// segment found, even when it is not long enough to accept.
    public struct Diagnosis {
        public let estimate: Estimate?
        public let reasonCode: String
        public let peakCount: Int
        public let intervalMedian: TimeInterval?
        public let intervalCV: Double?
    }

    public static func estimate(_ frames: [PPGCameraFrame]) -> Estimate? {
        diagnose(frames).estimate
    }

    /// Peaks are local maxima of inverted optical intensity after removing its
    /// slow baseline and smoothing camera noise. Filter coefficients use the
    /// actual presentation-time differences, including at variable frame rates.
    ///
    /// Acceptance requires one contiguous stable heartbeat segment: every
    /// interval inside the segment stays within the same range and consistency
    /// bars as before, and the segment must span most of the window. Unstable
    /// head/tail portions (settling, initial motion) may fall outside the
    /// segment, but an interior missing or extra beat still rejects the
    /// recording instead of being deleted.
    public static func diagnose(_ frames: [PPGCameraFrame]) -> Diagnosis {
        func reject(_ code: String, peaks: Int = 0,
                    median: TimeInterval? = nil, cv: Double? = nil) -> Diagnosis {
            Diagnosis(estimate: nil, reasonCode: code, peakCount: peaks,
                      intervalMedian: median, intervalCV: cv)
        }
        guard PPGCaptureQuality.assess(frames) == .readyForAnalysis,
              let first = frames.first, let last = frames.last else {
            return reject("E-QUALITY")
        }

        var baseline = first.redLevel
        var smoothed = 0.0
        var previousTime = first.timestamp
        var samples: [(time: TimeInterval, value: Double)] = []
        for frame in frames.dropFirst() {
            let dt = frame.timestamp - previousTime
            baseline += (1 - exp(-dt / 0.5)) * (frame.redLevel - baseline)
            smoothed += (1 - exp(-dt / 0.06)) * (baseline - frame.redLevel - smoothed)
            previousTime = frame.timestamp
            if frame.timestamp - first.timestamp >= 1 {
                samples.append((frame.timestamp, smoothed))
            }
        }

        // Thresholds from the whole window first. If that fails, retry with
        // thresholds from the later window only, so a large-amplitude settling
        // or adjustment head cannot mask the stable pulse that follows. The
        // acceptance bars below are identical for both passes.
        let tail = samples.filter { $0.time - first.timestamp >= 3 }
        var times = Self.peakTimes(samples: samples, thresholdSamples: samples)
        let retry = Self.peakTimes(samples: samples, thresholdSamples: tail)
        if retry.count > times.count { times = retry }
        guard !times.isEmpty else {
            let levels = samples.map(\.value).sorted()
            let swing = levels.count >= 3
                ? levels[(levels.count - 1) * 9 / 10] - levels[(levels.count - 1) / 10] : 0
            return reject(swing >= 0.001 ? "E-PEAKS" : "E-SWING")
        }

        guard times.count >= 2 else { return reject("E-PEAKS", peaks: times.count) }
        let intervals = zip(times.dropFirst(), times).map { $0.0 - $0.1 }

        // Longest contiguous run of intervals that are each in range and
        // consistent with the run median. Interior defects break the run.
        var best: (start: Int, end: Int)? // interval indices, inclusive
        for start in intervals.indices {
            guard (0.33...1.5).contains(intervals[start]) else { continue }
            var end = start
            while end + 1 < intervals.count {
                let candidate = Array(intervals[start...end + 1])
                let median = Self.median(candidate)
                guard candidate.allSatisfy({ (0.33...1.5).contains($0)
                    && abs($0 - median) <= 0.20 * median }) else { break }
                end += 1
            }
            if let current = best {
                if times[end + 1] - times[start] > times[current.end + 1] - times[current.start] {
                    best = (start, end)
                }
            } else {
                best = (start, end)
            }
        }

        guard let segment = best else { return reject("E-INTERVALS", peaks: times.count) }
        let segmentIntervals = Array(intervals[segment.start...segment.end])
        let median = Self.median(segmentIntervals)
        let mean = segmentIntervals.reduce(0, +) / Double(segmentIntervals.count)
        let variance = segmentIntervals.reduce(0) { $0 + ($1 - mean) * ($1 - mean) }
            / Double(segmentIntervals.count)
        let cv = mean > 0 ? sqrt(variance) / mean : nil
        let segmentPeaks = segmentIntervals.count + 1
        let segmentSpan = times[segment.end + 1] - times[segment.start]
        guard segmentPeaks >= 6,
              segmentSpan >= 0.65 * (last.timestamp - first.timestamp - 1) else {
            return reject("E-SEGMENT", peaks: times.count, median: median, cv: cv)
        }
        return Diagnosis(
            estimate: Estimate(beatsPerMinute: 60 / median, intervals: segmentIntervals),
            reasonCode: "E-OK", peakCount: times.count,
            intervalMedian: median, intervalCV: cv)
    }


    /// Hysteresis peak detection: each excursion must cross both thresholds.
    /// An isolated spike or multiple local maxima during a single excursion
    /// count once.
    private static func peakTimes(samples: [(time: TimeInterval, value: Double)],
                                  thresholdSamples: [(time: TimeInterval, value: Double)]) -> [TimeInterval] {
        let levels = thresholdSamples.map(\.value).sorted()
        guard levels.count >= 3 else { return [] }
        let p10 = levels[(levels.count - 1) / 10]
        let p90 = levels[(levels.count - 1) * 9 / 10]
        let swing = p90 - p10
        guard swing >= 0.001 else { return [] }
        let lower = p10 + swing * 0.3
        let upper = p10 + swing * 0.7
        var peak: (time: TimeInterval, value: Double)?
        var times: [TimeInterval] = []
        var armed = false
        for sample in samples {
            if sample.value <= lower {
                if let peak { times.append(peak.time) }
                peak = nil
                armed = true
            } else if armed && sample.value >= upper && sample.value > (peak?.value ?? -.infinity) {
                peak = sample
            }
        }
        return times
    }

    private static func median(_ values: [TimeInterval]) -> TimeInterval {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return (sorted[(sorted.count - 1) / 2] + sorted[middle]) / 2
    }
}
