import Foundation

/// Experimental repeatability check, not clinical validation. The caller
/// submits only independently quality-gated optical rounds.
public struct PulsePrecisionSeries: Codable, Equatable, Identifiable, Sendable {
    public static let targetDuration: TimeInterval = 30
    public static let minimumMeasuredDuration: TimeInterval = 29
    public static let restDuration: TimeInterval = 15
    public static let maximumSpread: Double = 5
    public static let roundCount = 3
    public let id: UUID
    public private(set) var rounds: [PulseMeasurementSession.Optical]
    public init(id: UUID = UUID()) { self.id = id; rounds = [] }

    public enum Admission: Equatable, Sendable {
        case accepted, invalid, insufficientDuration, insufficientRest, handMismatch, complete
    }
    @discardableResult public mutating func append(_ optical: PulseMeasurementSession.Optical) -> Admission {
        guard rounds.count < Self.roundCount else { return .complete }
        guard optical.hasValidMetadata else { return .invalid }
        guard optical.end.timeIntervalSince(optical.start) >= Self.minimumMeasuredDuration else { return .insufficientDuration }
        if let last = rounds.last, optical.start.timeIntervalSince(last.end) < Self.restDuration { return .insufficientRest }
        if let first = rounds.first, first.hand != optical.hand { return .handMismatch }
        rounds.append(optical)
        return .accepted
    }
    public var isComplete: Bool { rounds.count == Self.roundCount }
    public var spread: Double? {
        guard isComplete, let lo = rounds.map(\.rate).min(), let hi = rounds.map(\.rate).max() else { return nil }
        return hi - lo
    }
    public var median: Double? {
        guard let spread, spread <= Self.maximumSpread else { return nil }
        return rounds.map(\.rate).sorted()[1]
    }
}
