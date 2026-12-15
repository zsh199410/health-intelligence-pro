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
    /// Real selected-channel intensity samples, relative to the first camera PTS.
    /// Never stores camera images or invents interpolated samples.
    public struct Trace: Codable, Equatable, Sendable {
        public struct Point: Codable, Equatable, Sendable {
            public let seconds: Double
            public let intensity: Double
            public init(seconds: Double, intensity: Double) { self.seconds = seconds; self.intensity = intensity }
        }
        public let channel: String
        public let points: [Point]
        public init?(channel: String, points: [Point]) {
            guard ["red", "green", "blue"].contains(channel), (2...4096).contains(points.count),
                  points.first?.seconds == 0,
                  points.allSatisfy({ $0.seconds.isFinite && $0.seconds >= 0 && $0.intensity.isFinite && (0...1).contains($0.intensity) }),
                  zip(points.dropFirst(), points).allSatisfy({ $0.0.seconds > $0.1.seconds }) else { return nil }
            self.channel = channel; self.points = points
        }
        public var segments: [[Point]] {
            var result: [[Point]] = []
            for point in points {
                if let previous = result.last?.last, point.seconds - previous.seconds <= 0.15 {
                    result[result.count - 1].append(point)
                } else { result.append([point]) }
            }
            return result
        }
    }
    public struct Entry: Codable, Equatable, Identifiable, Sendable {
        public let id: UUID
        public let optical: PulseMeasurementSession.Optical
        public var waveform: WaveformSummary?
        public var trace: Trace?
        public var signalFeatures: PulseSignalFeatures?
        public var session: PulseMeasurementSession?
        public var ecgClassification: String?
        /// Watch latest heart rate seen when the report was opened.
        /// Optional so archives written before this field still decode;
        /// nil means no watch rate was recorded, never zero.
        public var watchRate: Double?
        public init(id: UUID = UUID(), optical: PulseMeasurementSession.Optical,
                    waveform: WaveformSummary?, trace: Trace? = nil, signalFeatures: PulseSignalFeatures? = nil, session: PulseMeasurementSession? = nil, ecgClassification: String? = nil) {
            self.id = id; self.optical = optical; self.waveform = waveform; self.trace = trace; self.signalFeatures = signalFeatures; self.session = session
            self.ecgClassification = ecgClassification
            self.watchRate = nil
        }
    }
    public let schemaVersion: Int
    public private(set) var entries: [Entry]
    // Optional for backwards-compatible decoding of existing v1 files.
    private var precisionSeries: [PulsePrecisionSeries]?
    public init() { schemaVersion = 1; entries = []; precisionSeries = nil }
    /// Validate decoded archives before any view or writer can use their data.
    /// Preserve valid legacy entries without trace, hand or a complete session.
    public var isValid: Bool {
        guard schemaVersion == 1, Set(entries.map(\.id)).count == entries.count,
              entries.allSatisfy({ $0.optical.hasValidMetadata }) else { return false }
        for entry in entries {
            // Full acquisition identity must be unambiguous.
            guard entries.filter({ $0.optical == entry.optical }).count == 1 else { return false }
            if let wave = entry.waveform {
                guard WaveformSummary(frameCount: wave.frameCount, duration: wave.duration,
                                      minimum: wave.minimum, maximum: wave.maximum) != nil else { return false }
            }
            if let trace = entry.trace {
                guard Trace(channel: trace.channel, points: trace.points) != nil,
                      trace.channel == entry.optical.channel else { return false }
            }
            if let features = entry.signalFeatures {
                guard PulseSignalFeatures(intervalsSeconds: features.intervalsSeconds) != nil,
                      features.coverage(of: entry.optical.end.timeIntervalSince(entry.optical.start)) != nil else { return false }
            }
            if let session = entry.session {
                guard session.phase == .summary, session.optical == entry.optical,
                      session.opticalStatus == .synchronized,
                      session.isValidArchivedSummary else { return false }
            } else if entry.ecgClassification != nil { return false }
            if entry.ecgClassification != nil, entry.session?.ecg.status != .synchronized { return false }
            if let watchRate = entry.watchRate,
               !(watchRate.isFinite && (20...250).contains(watchRate)) { return false }
        }
        let groups = precisionSeries ?? []
        guard Set(groups.map(\.id)).count == groups.count else { return false }
        for group in groups {
            var replay = PulsePrecisionSeries(id: group.id)
            for round in group.rounds {
                guard entries.contains(where: { $0.optical == round }),
                      replay.append(round) == .accepted else { return false }
            }
            guard replay.isComplete, replay == group else { return false }
        }
        return true
    }
    public var completedPrecisionSeries: [PulsePrecisionSeries] {
        (precisionSeries ?? []).sorted { ($0.rounds.last?.end ?? .distantPast) > ($1.rounds.last?.end ?? .distantPast) }
    }

    @discardableResult public mutating func upsertPrecisionSeries(_ value: PulsePrecisionSeries) -> Bool {
        guard value.isComplete, value.rounds.allSatisfy({ round in entries.contains(where: { $0.optical == round }) }) else { return false }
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

    /// Commit a round and (on round three) its complete group in one value
    /// transaction. The caller persists the new archive before advancing UI.
    public mutating func recordPrecisionRound(_ optical: PulseMeasurementSession.Optical,
        prior: PulsePrecisionSeries, waveform: WaveformSummary?, trace: Trace? = nil,
        signalFeatures: PulseSignalFeatures? = nil) -> PulsePrecisionSeries? {
        guard !completedPrecisionSeries.contains(where: { $0.id == prior.id }),
              prior.rounds.allSatisfy({ round in entries.contains(where: { $0.optical == round }) }) else { return nil }
        var next = PulsePrecisionSeries(id: prior.id)
        for round in prior.rounds {
            guard next.append(round) == .accepted else { return nil }
        }
        guard next.append(optical) == .accepted else { return nil }
        var updated = self
        guard updated.upsertCapture(optical, waveform: waveform, trace: trace, signalFeatures: signalFeatures) else { return nil }
        if next.isComplete {
            guard updated.upsertPrecisionSeries(next) else { return nil }
        }
        self = updated
        return next
    }

    /// Record the watch latest heart rate for an existing capture once.
    /// First value wins so reopening an old report cannot rewrite the
    /// comparison with a much later watch reading.
    @discardableResult public mutating func attachWatchRate(
        _ optical: PulseMeasurementSession.Optical, watchRate: Double
    ) -> Bool {
        guard watchRate.isFinite, (20...250).contains(watchRate),
              let index = entries.firstIndex(where: { $0.optical == optical }),
              entries[index].watchRate == nil else { return false }
        entries[index].watchRate = watchRate
        return true
    }

    @discardableResult public mutating func upsertCapture(_ optical: PulseMeasurementSession.Optical, waveform: WaveformSummary?, trace: Trace? = nil, signalFeatures: PulseSignalFeatures? = nil) -> Bool {
        guard optical.hasValidMetadata else { return false }
        if let waveform {
            guard WaveformSummary(frameCount: waveform.frameCount, duration: waveform.duration,
                                  minimum: waveform.minimum, maximum: waveform.maximum) != nil else { return false }
        }
        if let trace {
            guard Trace(channel: trace.channel, points: trace.points) != nil,
                  trace.channel == optical.channel else { return false }
        }
        if let signalFeatures {
            guard PulseSignalFeatures(intervalsSeconds: signalFeatures.intervalsSeconds) != nil,
                  signalFeatures.coverage(of: optical.end.timeIntervalSince(optical.start)) != nil else { return false }
        }
        if let index = entries.firstIndex(where: { $0.optical == optical }) {
            if let waveform { entries[index].waveform = waveform }
            if let trace { entries[index].trace = trace }
            if let signalFeatures { entries[index].signalFeatures = signalFeatures }
        } else {
            entries.append(Entry(optical: optical, waveform: waveform, trace: trace, signalFeatures: signalFeatures))
        }
        return true
    }
    @discardableResult public mutating func attachSession(_ session: PulseMeasurementSession, ecgClassification: String?) -> Bool {
        guard session.isValidArchivedSummary, let optical = session.optical else { return false }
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
    /// Backup import: append entries whose identity and acquisition window
    /// are both new. Existing records always win; invalid results roll back.
    @discardableResult public mutating func mergeEntries(_ incoming: [Entry]) -> Int {
        var next = self
        var added = 0
        for entry in incoming {
            guard !next.entries.contains(where: { $0.id == entry.id || $0.optical == entry.optical }) else { continue }
            next.entries.append(entry)
            added += 1
        }
        guard next.isValid else { return 0 }
        self = next
        return added
    }
    public var newestFirst: [Entry] { entries.sorted { $0.optical.start > $1.optical.start } }
}
