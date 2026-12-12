import Foundation

/// Pure session policy. The capture adapter must only submit a measurement
/// that has passed the existing PPG quality gate. No sensor or clinical inference.
public struct PulseMeasurementSession: Codable, Equatable, Sendable {
    public enum Metric: String, Codable, CaseIterable, Sendable {
        case heartRate, hrvSDNN, oxygenSaturation, respiratoryRate
    }
    public enum Phase: String, Codable, Sendable {
        case preparation, baseline, optical, ecg, summary, cancelled
    }
    public enum Status: String, Codable, Sendable {
        case pending, waiting, synchronized, outsideSession, timedOut, skipped, rejected
    }
    public enum Source: String, Codable, Sendable {
        case appleWatch, other, unknown
    }
    public struct Sample: Codable, Equatable, Sendable {
        public let value: Double
        public let start: Date
        public let end: Date
        public let source: Source
        public let sourceLabel: String
        public init(value: Double, start: Date, end: Date, source: Source, sourceLabel: String) {
            self.value = value; self.start = start; self.end = end
            self.source = source; self.sourceLabel = sourceLabel
        }
        fileprivate var isWellFormed: Bool {
            value.isFinite && value > 0 && start.timeIntervalSinceReferenceDate.isFinite &&
            end.timeIntervalSinceReferenceDate.isFinite && end >= start
        }
        fileprivate func matches(since: Date, now: Date) -> Bool {
            isWellFormed && source == .appleWatch && start >= since && end <= now
        }
    }
    public struct Reading: Codable, Equatable, Sendable {
        public fileprivate(set) var status: Status = .pending
        public fileprivate(set) var sample: Sample?
    }
    public enum MeasurementHand: String, Codable, CaseIterable, Sendable {
        case left = "左手", right = "右手"
    }
    public struct Optical: Codable, Equatable, Sendable {
        public let rate: Double
        public let start: Date
        public let end: Date
        public let peakCount: Int
        public let coefficientOfVariation: Double
        public let channel: String
        public let coverage: Double
        /// Self-reported hand of the index finger covering the camera.
        public let hand: MeasurementHand?
        public init(rate: Double, start: Date, end: Date, peakCount: Int,
                    coefficientOfVariation: Double, channel: String, coverage: Double, hand: MeasurementHand? = nil) {
            self.rate = rate; self.start = start; self.end = end; self.peakCount = peakCount
            self.coefficientOfVariation = coefficientOfVariation
            self.channel = channel; self.coverage = coverage; self.hand = hand
        }
        var hasValidMetadata: Bool {
            rate.isFinite && rate > 0 && start.timeIntervalSinceReferenceDate.isFinite &&
            end.timeIntervalSinceReferenceDate.isFinite && end > start && peakCount > 0 &&
            coefficientOfVariation.isFinite && coefficientOfVariation >= 0 &&
            !channel.isEmpty && coverage.isFinite && coverage > 0 && coverage <= 1
        }
    }
    public let id: UUID
    public let createdAt: Date
    public private(set) var phase: Phase = .preparation
    public private(set) var phaseStartedAt: Date
    public private(set) var baseline: [Metric: Reading]
    public private(set) var optical: Optical?
    public private(set) var opticalStatus: Status = .pending
    public private(set) var ecg = Reading()

    public init(id: UUID = UUID(), createdAt: Date) {
        self.id = id; self.createdAt = createdAt; phaseStartedAt = createdAt
        baseline = Dictionary(uniqueKeysWithValues: Metric.allCases.map { ($0, Reading()) })
    }

    @discardableResult public mutating func beginBaseline(at now: Date) -> Bool {
        guard phase == .preparation, now >= phaseStartedAt else { return false }
        phase = .baseline; phaseStartedAt = now
        for metric in Metric.allCases { baseline[metric] = Reading(status: .waiting) }
        return true
    }

    @discardableResult public mutating func receiveBaseline(_ sample: Sample, for metric: Metric, now: Date, requestedSince: Date? = nil) -> Bool {
        guard phase == .baseline, now >= phaseStartedAt,
              let current = baseline[metric], current.status != .skipped,
              current.status != .timedOut else { return false }
        let cutoff = max(phaseStartedAt, requestedSince ?? phaseStartedAt)
        guard sample.matches(since: cutoff, now: now) else {
            if current.status != .synchronized { baseline[metric] = Reading(status: .outsideSession, sample: sample.isWellFormed ? sample : nil) }
            return false
        }
        if let old = current.sample, current.status == .synchronized, old.end >= sample.end { return false }
        baseline[metric] = Reading(status: .synchronized, sample: sample)
        return true
    }

    public mutating func timeoutBaseline(_ metric: Metric) {
        guard phase == .baseline, let reading = baseline[metric],
              reading.status == .waiting || reading.status == .outsideSession else { return }
        baseline[metric] = Reading(status: .timedOut)
    }

    public mutating func retryBaseline(_ metric: Metric) {
        guard phase == .baseline, baseline[metric]?.status == .timedOut else { return }
        baseline[metric] = Reading(status: .waiting)
    }

    public mutating func skipBaseline(_ metric: Metric) {
        guard phase == .baseline, baseline[metric]?.status != .synchronized else { return }
        baseline[metric] = Reading(status: .skipped)
    }

    @discardableResult public mutating func beginOptical(at now: Date) -> Bool {
        guard phase == .baseline, now >= phaseStartedAt,
              baseline.values.allSatisfy({ $0.status == .synchronized || $0.status == .skipped }) else { return false }
        phase = .optical; phaseStartedAt = now; opticalStatus = .waiting
        return true
    }

    /// A rejected capture never carries a numerical result into the session.
    @discardableResult public mutating func receiveOptical(_ measurement: Optical?, qualityPassed: Bool, now: Date) -> Bool {
        guard phase == .optical, opticalStatus == .waiting, now >= phaseStartedAt else { return false }
        guard qualityPassed, let measurement, measurement.hasValidMetadata,
              measurement.start >= phaseStartedAt, measurement.end <= now else {
            optical = nil; opticalStatus = .rejected; return false
        }
        optical = measurement; opticalStatus = .synchronized
        return true
    }

    /// Reset the capture time boundary before every new camera attempt, including
    /// when a completed but unaccepted capture is replaced by a new attempt.
    @discardableResult public mutating func beginOpticalAttempt(at now: Date) -> Bool {
        guard phase == .optical, opticalStatus == .waiting || opticalStatus == .rejected,
              now >= phaseStartedAt else { return false }
        phaseStartedAt = now
        optical = nil
        opticalStatus = .waiting
        return true
    }

    @discardableResult public mutating func retryOptical(at now: Date) -> Bool {
        guard phase == .optical, opticalStatus == .rejected, now >= phaseStartedAt else { return false }
        phaseStartedAt = now; opticalStatus = .waiting; return true
    }

    @discardableResult public mutating func beginECG(at now: Date) -> Bool {
        guard phase == .optical, opticalStatus == .synchronized, let optical,
              now >= optical.end else { return false }
        phase = .ecg; phaseStartedAt = now; ecg = Reading(status: .waiting)
        return true
    }

    @discardableResult public mutating func receiveECG(_ sample: Sample, now: Date) -> Bool {
        guard phase == .ecg, now >= phaseStartedAt,
              ecg.status == .waiting || ecg.status == .outsideSession else { return false }
        guard sample.matches(since: phaseStartedAt, now: now) else {
            ecg = Reading(status: .outsideSession, sample: sample.isWellFormed ? sample : nil); return false
        }
        ecg = Reading(status: .synchronized, sample: sample); return true
    }

    public mutating func timeoutECG() {
        guard phase == .ecg, ecg.status == .waiting || ecg.status == .outsideSession else { return }
        ecg = Reading(status: .timedOut)
    }

    public mutating func retryECG(at now: Date) {
        guard phase == .ecg, ecg.status == .timedOut, now >= phaseStartedAt else { return }
        phaseStartedAt = now; ecg = Reading(status: .waiting)
    }

    public mutating func skipECG() {
        guard phase == .ecg, ecg.status != .synchronized else { return }
        ecg = Reading(status: .skipped)
    }

    @discardableResult public mutating func finish(at now: Date) -> Bool {
        guard phase == .ecg, now >= phaseStartedAt,
              ecg.status == .synchronized || ecg.status == .skipped else { return false }
        if let sample = ecg.sample, ecg.status == .synchronized, now < sample.end { return false }
        phase = .summary; phaseStartedAt = now; return true
    }

    public mutating func cancel() {
        guard phase != .summary else { return }
        phase = .cancelled
    }

    /// Replay-independent bounds for an archived summary. The old flow does
    /// not store every transition timestamp, so never infer missing transitions.
    var isValidArchivedSummary: Bool {
        guard phase == .summary, opticalStatus == .synchronized,
              createdAt.timeIntervalSinceReferenceDate.isFinite,
              phaseStartedAt.timeIntervalSinceReferenceDate.isFinite,
              let optical, optical.hasValidMetadata,
              createdAt <= optical.start, optical.end <= phaseStartedAt,
              Set(baseline.keys) == Set(Metric.allCases) else { return false }
        for reading in baseline.values {
            switch reading.status {
            case .synchronized:
                guard let sample = reading.sample,
                      sample.matches(since: createdAt, now: optical.start) else { return false }
            case .skipped:
                guard reading.sample == nil else { return false }
            default: return false
            }
        }
        switch ecg.status {
        case .synchronized:
            guard let sample = ecg.sample,
                  sample.matches(since: optical.end, now: phaseStartedAt) else { return false }
        case .skipped:
            guard ecg.sample == nil else { return false }
        default: return false
        }
        return true
    }

    /// Sequential readings are not simultaneous or beat-to-beat synchronized.
    public var hasCompleteComparison: Bool {
        phase == .summary && optical != nil && ecg.status == .synchronized &&
        baseline.values.allSatisfy { $0.status == .synchronized }
    }

    public var opticalECGDifference: Double? {
        guard phase == .summary, let optical, ecg.status == .synchronized,
              let sample = ecg.sample else { return nil }
        return abs(optical.rate - sample.value)
    }
}
