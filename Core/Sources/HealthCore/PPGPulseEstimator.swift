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
        /// Channel that produced this diagnosis: "red", "green" or "blue".
        public let channel: String
        /// Camera presentation times bounding the accepted stable segment,
        /// so callers can judge contact over the segment actually reported
        /// instead of the whole window. Nil when no segment was accepted.
        public let segmentStartTime: TimeInterval?
        public let segmentEndTime: TimeInterval?
    }

    public static func estimate(_ frames: [PPGCameraFrame]) -> Estimate? {
        diagnose(frames).estimate
    }

    /// Each color channel is detrended (linear trend removed, then slow
    /// baseline tracking), normalized by its mean level so channels are
    /// comparable, and peak-detected independently. The channel with the
    /// strongest relative pulsation is tried first; acceptance bars are the
    /// same for every channel. Fingertip recordings often pulsate more
    /// strongly in green than in red, while red drifts with pressure and
    /// illumination, so a single fixed channel misses valid recordings.
    ///
    /// Acceptance requires one contiguous stable heartbeat segment: every
    /// interval inside the segment stays within the same range and consistency
    /// bars as before, and the segment must span most of the window. Unstable
    /// head/tail portions (settling, initial motion) may fall outside the
    /// segment, but an interior missing or extra beat still rejects the
    /// recording instead of being deleted.
    public static func diagnose(_ frames: [PPGCameraFrame]) -> Diagnosis {
        guard PPGCaptureQuality.assess(frames) == .readyForAnalysis,
              frames.first != nil, frames.last != nil else {
            return Diagnosis(estimate: nil, reasonCode: "E-QUALITY", peakCount: 0,
                             intervalMedian: nil, intervalCV: nil, channel: "red",
                             segmentStartTime: nil, segmentEndTime: nil)
        }
        let channels: [(name: String, values: [Double])] = [
            ("red", frames.map(\.redLevel)),
            ("green", frames.map(\.greenLevel)),
            ("blue", frames.map(\.blueLevel))
        ]
        var attempts: [(score: Double, diagnosis: Diagnosis)] = []
        for channel in channels {
            let mean = channel.values.reduce(0, +) / Double(max(1, channel.values.count))
            guard mean > 0.003 else { continue } // green can sit near 0.01 under a firm fingertip yet carry the clearest pulse
            let samples = Self.detrendedSamples(frames: frames, values: channel.values)
                .map { (time: $0.time, value: $0.value / mean) }
            let levels = samples.map(\.value).sorted()
            guard levels.count >= 3 else { continue }
            let swing = levels[(levels.count - 1) * 9 / 10] - levels[(levels.count - 1) / 10]
            // Rank by relative modulation depth (detrended standard
            // deviation over the mean level; samples are already
            // mean-normalized). Blue is penalized: at low torch levels its
            // mean is tiny, so slow drift inflates its relative swing and
            // it produced only a handful of peaks on device while red and
            // green carried the pulse. Blue wins only when its depth is
            // more than 1.5x the red/green depth.
            let sampleMean = samples.reduce(0) { $0 + $1.value } / Double(samples.count)
            let depth = sqrt(samples.reduce(0) {
                $0 + ($1.value - sampleMean) * ($1.value - sampleMean)
            } / Double(samples.count))
            let score = channel.name == "blue" ? depth / 1.5 : depth
            attempts.append((score, Self.diagnoseChannel(
                frames: frames, samples: samples, swing: swing, channel: channel.name)))
        }
        let ordered = attempts.sorted { $0.score > $1.score }
        let valid = ordered.filter { $0.diagnosis.estimate != nil }
        // Independently analyzable channels must agree. A large optical swing
        // alone cannot resolve motion, harmonics or conflicting periodicities.
        // This is an experimental rejection threshold, not an accuracy claim.
        // Two channels agreeing within the tolerance corroborate each other;
        // a lone dissenting third channel (blue in particular is known to
        // lock onto drift/harmonics at low torch levels) does not veto a
        // corroborated pair. With no agreeing pair, conflict still rejects.
        func agree(_ a: Double, _ b: Double) -> Bool {
            abs(a - b) <= max(5, 0.10 * min(a, b))
        }
        if let corroborated = valid.first(where: { candidate in
            guard let rate = candidate.diagnosis.estimate?.beatsPerMinute else { return false }
            return valid.contains {
                $0.diagnosis.channel != candidate.diagnosis.channel
                    && ($0.diagnosis.estimate.map { agree($0.beatsPerMinute, rate) } ?? false)
            }
        }) {
            return corroborated.diagnosis
        }
        if valid.count >= 2, let best = valid.first {
            return Diagnosis(estimate: nil, reasonCode: "E-CHANNEL-CONFLICT",
                             peakCount: best.diagnosis.peakCount,
                             intervalMedian: best.diagnosis.intervalMedian,
                             intervalCV: best.diagnosis.intervalCV, channel: best.diagnosis.channel,
                             segmentStartTime: nil, segmentEndTime: nil)
        }
        if let accepted = valid.first {
            return accepted.diagnosis
        }
        if let best = ordered.max(by: { $0.diagnosis.peakCount < $1.diagnosis.peakCount }) {
            return best.diagnosis
        }
        return Diagnosis(estimate: nil, reasonCode: "E-SWING", peakCount: 0,
                         intervalMedian: nil, intervalCV: nil, channel: "red",
                         segmentStartTime: nil, segmentEndTime: nil)
    }

    /// Linear trend removal first, so a steady brightness ramp from pressure
    /// or illumination cannot widen the detection thresholds, then slow
    /// baseline tracking and light smoothing. Filter coefficients use actual
    /// presentation-time differences, including at variable frame rates.
    private static func detrendedSamples(frames: [PPGCameraFrame],
                                         values: [Double]) -> [(time: TimeInterval, value: Double)] {
        guard let first = frames.first else { return [] }
        let times = frames.map { $0.timestamp - first.timestamp }
        let count = Double(frames.count)
        let meanTime = times.reduce(0, +) / count
        let meanValue = values.reduce(0, +) / count
        let denominator = times.reduce(0) { $0 + ($1 - meanTime) * ($1 - meanTime) }
        let slope = denominator > 0
            ? zip(times, values).reduce(0) { $0 + ($1.0 - meanTime) * ($1.1 - meanValue) } / denominator
            : 0
        let detrended = zip(times, values).map { $0.1 - slope * ($0.0 - meanTime) }

        var baseline = detrended.first ?? 0
        var smoothed = 0.0
        var previousTime = first.timestamp
        var samples: [(time: TimeInterval, value: Double)] = []
        for (frame, value) in zip(frames.dropFirst(), detrended.dropFirst()) {
            let dt = frame.timestamp - previousTime
            baseline += (1 - exp(-dt / 0.25)) * (value - baseline)
            smoothed += (1 - exp(-dt / 0.04)) * (baseline - value - smoothed)
            previousTime = frame.timestamp
            if frame.timestamp - first.timestamp >= 1 {
                samples.append((frame.timestamp, smoothed))
            }
        }
        // Centered 3-sample moving average: together with the slow
        // baseline subtraction above this is a band-pass that suppresses
        // slow pressure/illumination drift and single-frame noise before
        // peak detection, without shifting peak times.
        guard samples.count >= 3 else { return samples }
        return samples.indices.map { index in
            let lo = max(0, index - 1)
            let hi = min(samples.count - 1, index + 1)
            let window = samples[lo...hi]
            return (time: samples[index].time,
                    value: window.reduce(0) { $0 + $1.value } / Double(window.count))
        }
    }

    private static func diagnoseChannel(frames: [PPGCameraFrame],
                                        samples: [(time: TimeInterval, value: Double)],
                                        swing: Double, channel: String) -> Diagnosis {
        guard let first = frames.first, let last = frames.last else {
            return Diagnosis(estimate: nil, reasonCode: "E-QUALITY", peakCount: 0,
                             intervalMedian: nil, intervalCV: nil, channel: channel,
                             segmentStartTime: nil, segmentEndTime: nil)
        }
        // Relative swing gate on the DC-normalized signal (0.2% modulation).
        guard swing >= 0.002 else {
            return Diagnosis(estimate: nil, reasonCode: "E-SWING", peakCount: 0,
                             intervalMedian: nil, intervalCV: nil, channel: channel,
                             segmentStartTime: nil, segmentEndTime: nil)
        }

        // Thresholds from the whole window first, then from the later
        // window only, so a large-amplitude settling head cannot mask the
        // stable pulse. Both peak sets face the same acceptance bars; the
        // winner is chosen by acceptance and stable-segment span, never by
        // raw peak count alone (more peaks can mean harmonic double-counts).
        let tail = samples.filter { $0.time - first.timestamp >= 3 }
        let whole = Self.evaluatePeakTimes(
            Self.peakTimes(samples: samples, thresholdSamples: samples),
            first: first, last: last, channel: channel)
        let retry = Self.evaluatePeakTimes(
            Self.peakTimes(samples: samples, thresholdSamples: tail),
            first: first, last: last, channel: channel)
        return Self.preferred(whole, retry)
    }

    private static func preferred(_ a: Diagnosis, _ b: Diagnosis) -> Diagnosis {
        let aSpan = (a.segmentEndTime ?? 0) - (a.segmentStartTime ?? 0)
        let bSpan = (b.segmentEndTime ?? 0) - (b.segmentStartTime ?? 0)
        if (a.estimate != nil) != (b.estimate != nil) {
            return a.estimate != nil ? a : b
        }
        if a.estimate != nil { return bSpan > aSpan ? b : a }
        // Both rejected: keep the one that found the longer stable run
        // (reported via peak count of the segment-bearing diagnosis),
        // so diagnostics describe the best evidence, not the noisiest.
        if a.reasonCode == "E-SEGMENT" || b.reasonCode == "E-SEGMENT" {
            if a.reasonCode != b.reasonCode {
                return a.reasonCode == "E-SEGMENT" ? a : b
            }
        }
        return b.peakCount > a.peakCount ? b : a
    }

    private static func evaluatePeakTimes(
        _ times: [TimeInterval], first: PPGCameraFrame,
        last: PPGCameraFrame, channel: String) -> Diagnosis {
        func reject(_ code: String, peaks: Int = 0,
                    median: TimeInterval? = nil, cv: Double? = nil) -> Diagnosis {
            Diagnosis(estimate: nil, reasonCode: code, peakCount: peaks,
                      intervalMedian: median, intervalCV: cv, channel: channel,
                      segmentStartTime: nil, segmentEndTime: nil)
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
              segmentSpan >= min(0.65 * (last.timestamp - first.timestamp - 1), 12) else {
            return reject("E-SEGMENT", peaks: times.count, median: median, cv: cv)
        }
        return Diagnosis(
            estimate: Estimate(beatsPerMinute: 60 / median, intervals: segmentIntervals),
            reasonCode: "E-OK", peakCount: times.count,
            intervalMedian: median, intervalCV: cv, channel: channel,
            segmentStartTime: times[segment.start],
            segmentEndTime: times[segment.end + 1])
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
        guard swing >= 0.002 else { return [] }
        let lower = p10 + swing * 0.25
        let upper = p10 + swing * 0.6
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
        // Flush a final excursion whose maximum was observed and has
        // started falling; dropping it loses the last beat and can push
        // an otherwise stable segment under the span bar. A peak sitting
        // on the very last sample is truncated and stays uncounted.
        if let peak, let lastSample = samples.last,
           peak.time < lastSample.time, lastSample.value < peak.value {
            times.append(peak.time)
        }
        return times
    }

    private static func median(_ values: [TimeInterval]) -> TimeInterval {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        return (sorted[(sorted.count - 1) / 2] + sorted[middle]) / 2
    }
}
