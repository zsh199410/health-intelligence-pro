import Foundation

/// Research-only features for a future, independently evaluated constitution
/// model. No questionnaire answers or derived labels in the feature vector.
/// No prediction, automatic storage, export or network operation.
public enum PulseConstitutionResearchFeatures {
    public static let schemaVersion = "optical-constitution-features-1"
    public struct Shape: Codable, Equatable, Sendable {
        public let algorithm: String
        public let beatCount: Int
        public let medianRiseSeconds: Double
        public let medianFallSeconds: Double
        public let medianWidthSeconds: Double
        public let relativeOpticalAmplitude: Double
        public let adjacentSimilarity: Double
    }
    public struct Round: Codable, Equatable, Sendable {
        public let recordID: UUID
        public let hand: PulseMeasurementSession.MeasurementHand
        public let channel: String
        public let durationSeconds: Double
        public let rate: Double
        public let sampleRateHz: Double
        public let maximumGapSeconds: Double
        public let contactFraction: Double
        public let intervalCount: Int
        public let intervalMedianMilliseconds: Double
        public let intervalCV: Double
        public let shape: Shape?
    }
    public struct Vector: Codable, Equatable, Sendable {
        public let schema: String
        public let assessmentID: UUID
        public let precision: Bool
        public let rounds: [Round]
    }
    /// Require each actual round, explicit hand, valid complete trace and
    /// contiguous accepted interval features. Missing morphology stays nil.
    public static func extract(_ assessment: PulseAssessment, entries: [PulseArchive.Entry]) -> Vector? {
        guard assessment.outcome == .accepted, !assessment.rounds.isEmpty else { return nil }
        let evidence = PulseAssessmentEvidence.match(assessment, entries: entries)
        var rounds: [Round] = []
        for item in evidence {
            guard let id = item.recordID, let hand = item.round.hand,
                  let trace = item.trace, let intervals = item.features,
                  let end = trace.points.last?.seconds, end > 0,
                  let maxGap = zip(trace.points.dropFirst(), trace.points).map({ $0.seconds - $1.seconds }).max()
                  else { return nil }
            let sampleRate = Double(trace.points.count - 1) / end
            guard sampleRate.isFinite, sampleRate > 0, maxGap.isFinite, maxGap > 0 else { return nil }
            let shape: Shape?
            switch PulseWaveformMorphology.analyze(trace, referenceRate: item.round.rate) {
            case .unavailable: shape = nil
            case .available(let value):
                shape = .init(algorithm: PulseWaveformMorphology.algorithmVersion, beatCount: value.beats.count,
                    medianRiseSeconds: value.median(\.riseSeconds), medianFallSeconds: value.median(\.fallSeconds),
                    medianWidthSeconds: value.median(\.halfHeightWidthSeconds),
                    relativeOpticalAmplitude: value.median(\.relativeAmplitude), adjacentSimilarity: value.adjacentSimilarity)
            }
            rounds.append(.init(recordID: id, hand: hand, channel: trace.channel, durationSeconds: end,
                rate: item.round.rate, sampleRateHz: sampleRate, maximumGapSeconds: maxGap,
                contactFraction: item.round.coverage, intervalCount: intervals.intervalsSeconds.count,
                intervalMedianMilliseconds: intervals.medianMilliseconds,
                intervalCV: intervals.coefficientOfVariation, shape: shape))
        }
        guard rounds.count == assessment.rounds.count, Set(rounds.map(\.recordID)).count == rounds.count else { return nil }
        return .init(schema: schemaVersion, assessmentID: assessment.id, precision: assessment.precision, rounds: rounds)
    }
}
