import Foundation

/// Versioned local archive. A capture is stored once by its real acquisition
/// window; attaching a completed session never invents a waveform or Watch data.
public struct PulseArchive: Codable, Equatable, Sendable {
    public struct WaveformSummary: Codable, Equatable, Sendable {
        public let frameCount: Int
        public let duration: Double
        public let minimum: Double
        public let maximum: Double
        public init?(frameCount: Int, duration: Double, minimum: Double, maximum: Double) {
            guard frameCount > 1, duration.isFinite, duration > 0,
                  minimum.isFinite, maximum.isFinite, maximum >= minimum else { return nil }
            self.frameCount = frameCount; self.duration = duration
            self.minimum = minimum; self.maximum = maximum
        }
    }
    public struct Entry: Codable, Equatable, Identifiable, Sendable {
        public let id: UUID
        public let optical: PulseMeasurementSession.Optical
        public var waveform: WaveformSummary?
        public var session: PulseMeasurementSession?
        public var ecgClassification: String?
        public init(id: UUID = UUID(), optical: PulseMeasurementSession.Optical,
                    waveform: WaveformSummary?, session: PulseMeasurementSession? = nil, ecgClassification: String? = nil) {
            self.id = id; self.optical = optical; self.waveform = waveform; self.session = session
            self.ecgClassification = ecgClassification
        }
    }
    public let schemaVersion: Int
    public private(set) var entries: [Entry]
    // Optional for backwards-compatible decoding of existing v1 files.
    private var precisionSeries: [PulsePrecisionSeries]?
    public init() { schemaVersion = 1; entries = []; precisionSeries = nil }
    public var completedPrecisionSeries: [PulsePrecisionSeries] {
        (precisionSeries ?? []).sorted { ($0.rounds.last?.end ?? .distantPast) > ($1.rounds.last?.end ?? .distantPast) }
    }

    @discardableResult public mutating func upsertPrecisionSeries(_ value: PulsePrecisionSeries) -> Bool {
        guard value.isComplete else { return false }
        var verified = PulsePrecisionSeries(id: value.id)
        for round in value.rounds {
            guard verified.append(round) == .accepted else { return false }
        }
        var groups = precisionSeries ?? []
        groups.removeAll { $0.id == verified.id }
        groups.append(verified)
        precisionSeries = groups
        return true
    }

    @discardableResult public mutating func upsertCapture(_ optical: PulseMeasurementSession.Optical, waveform: WaveformSummary?) -> Bool {
        guard optical.hasValidMetadata else { return false }
        if let index = entries.firstIndex(where: { $0.optical == optical }) {
            if let waveform { entries[index].waveform = waveform }
        } else {
            entries.append(Entry(optical: optical, waveform: waveform))
        }
        return true
    }
    @discardableResult public mutating func attachSession(_ session: PulseMeasurementSession, ecgClassification: String?) -> Bool {
        guard session.phase == .summary, let optical = session.optical else { return false }
        guard upsertCapture(optical, waveform: nil) else { return false }
        guard let index = entries.firstIndex(where: { $0.optical == optical }) else { return false }
        entries[index].session = session
        entries[index].ecgClassification = session.ecg.status == .synchronized ? ecgClassification : nil
        return true
    }
    public mutating func remove(_ id: UUID) {
        if let optical = entries.first(where: { $0.id == id })?.optical {
            // A removed round cannot remain embedded in a completed summary.
            precisionSeries?.removeAll { $0.rounds.contains(optical) }
        }
        entries.removeAll { $0.id == id }
    }
    public mutating func removePrecisionSeries(_ id: UUID) {
        precisionSeries?.removeAll { $0.id == id }
    }
    public var newestFirst: [Entry] { entries.sorted { $0.optical.start > $1.optical.start } }
}
