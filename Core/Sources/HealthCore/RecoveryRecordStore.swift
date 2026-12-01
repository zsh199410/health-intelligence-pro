import Foundation

/// How `RecoveryRecordStore.load()` ended. The main file is the single
/// authoritative state; the .bak mirror is never read here and never
/// auto-restored (GPT 7301487284: an untrusted old backup must not be
/// restored automatically).
public enum RecoveryRecordLoad: Equatable {
    /// The main file decoded. The generation is the stamped generation
    /// of the state itself.
    case loaded(state: RecoveryInputsState, generation: Int)
    /// No main file and no backup: first launch, or nothing ever saved.
    case empty
    /// No main file, but a .bak copy exists. Reported, never restored:
    /// the caller surfaces an explicit message instead of silently
    /// resurrecting possibly deleted records.
    case mainMissing(backupPresent: Bool)
    /// The main file exists but cannot be read right now (device locked /
    /// file protection). Distinct from corruption: nothing is lost, the
    /// file may become readable after unlock.
    case locked
    /// The main file exists but cannot be decoded, or cannot be read for
    /// a reason other than locking.
    case corrupted
}

/// The result of `RecoveryRecordStore.save(_:)`.
///
/// `mainSaved` is the only claim about the user's data: true means the
/// main file holds the new state. `backupIssue` is non-nil when the .bak
/// mirror could not be refreshed or the backup exclusion could not be
/// verified — an explicit failure of the backup step, never a silent one.
/// A save with `mainSaved == true` and a `backupIssue` still leaves the
/// user's new value authoritative; the caller must surface the issue
/// (it must not keep claiming the data is "never backed up").
public struct RecoveryRecordSave: Equatable {
    public let mainSaved: Bool
    public let generation: Int?
    public let backupIssue: String?
    /// The state as stamped (generation + 1), whether or not the save
    /// succeeded. The caller adopts it only when `mainSaved` is true.
    public let stampedState: RecoveryInputsState
    /// Why the main file was not updated; nil when `mainSaved` is true.
    public let failureReason: String?

    public init(mainSaved: Bool, generation: Int?, backupIssue: String?,
                stampedState: RecoveryInputsState, failureReason: String?) {
        self.mainSaved = mainSaved
        self.generation = generation
        self.backupIssue = backupIssue
        self.stampedState = stampedState
        self.failureReason = failureReason
    }
}

/// File persistence for `RecoveryInputsState`, with a verifiable
/// single-authoritative-state / generation contract (Build 31, GPT
/// 7301487284).
///
/// Layout inside `directoryURL` (PrivateRecovery):
/// - `inputs.json` — the main file, the only authority.
/// - `inputs.json.bak` — a mirror of the last verified main file, same
///   generation. Written and verified by `save()`; never read by `load()`.
/// - `inputs.json.tmp` — the staging file for one save.
///
/// Save order: encode the stamped state -> write tmp with complete file
/// protection -> re-read and decode tmp and require equality -> atomically
/// replace the main file -> refresh .bak (remove old, copy main, re-read
/// and decode and require equality). A failure refreshing .bak leaves the
/// main file correct and reports `backupIssue`; the stale .bak is removed
/// when possible so it can never be mistaken for a restore source.
///
/// Residual risk (stated, not promised away): a crash between the atomic
/// main-file replace and the .bak refresh leaves .bak one generation
/// stale. Because `load()` never reads .bak, that stale copy is inert:
/// it cannot resurrect a deleted record. Manual recovery must check the
/// generation stamped inside the file.
public struct RecoveryRecordStore {
    public let directoryURL: URL
    public private(set) var lastKnownGeneration: Int = 0

    /// Test-only fault injection: when true, the .bak refresh step is
    /// forced to fail so tests can assert the explicit `backupIssue`
    /// reporting. Never set in production code. A stale backup cannot be
    /// produced deterministically through the public filesystem API; the
    /// real copy path is verified by the round-trip test instead.
    public var simulateBackupFailure = false

    public init(directory: URL) {
        self.directoryURL = directory
    }

    private var fileURL: URL { directoryURL.appendingPathComponent("inputs.json") }
    private var backupURL: URL { fileURL.appendingPathExtension("bak") }
    private var tempURL: URL { fileURL.appendingPathExtension("tmp") }

    public mutating func load() -> RecoveryRecordLoad {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: fileURL.path) else {
            if fileManager.fileExists(atPath: backupURL.path) {
                return .mainMissing(backupPresent: true)
            }
            return .empty
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let state = try JSONDecoder().decode(RecoveryInputsState.self, from: data)
            lastKnownGeneration = state.generation
            return .loaded(state: state, generation: state.generation)
        } catch let error as NSError {
            if Self.isLockedReadError(error) { return .locked }
            return .corrupted
        }
    }

    /// True for a read failure caused by file protection / device lock,
    /// as opposed to a genuinely damaged file. `Data(contentsOf:)` reports
    /// a locked file as NSFileReadNoPermissionError (257); a raw POSIX
    /// EACCES (13) is accepted too.
    static func isLockedReadError(_ error: NSError) -> Bool {
        if error.code == NSFileReadNoPermissionError { return true }
        if error.domain == NSPOSIXErrorDomain && error.code == 13 { return true }
        return false
    }

    public mutating func save(_ state: RecoveryInputsState) -> RecoveryRecordSave {
        var stamped = state
        stamped.generation = lastKnownGeneration + 1
        let fileManager = FileManager.default
        let exclusionVerified = ensurePrivateDirectory()
        do {
            let data = try JSONEncoder().encode(stamped)
            // .completeFileProtection needs macOS 11+; the Core package
            // still compiles with a macOS 10.15 floor, so gate it.
            if #available(macOS 11.0, *) {
                try data.write(to: tempURL, options: [.completeFileProtection])
            } else {
                try data.write(to: tempURL)
            }
            // Validate by reading the temp file back before replacing.
            let roundTripped = try JSONDecoder().decode(RecoveryInputsState.self, from: Data(contentsOf: tempURL))
            guard roundTripped == stamped else {
                throw NSError(domain: "RecoveryRecordStore", code: 1,
                              userInfo: [NSLocalizedDescriptionKey: "校验重读与待保存内容不一致"])
            }
            if fileManager.fileExists(atPath: fileURL.path) {
                _ = try fileManager.replaceItemAt(fileURL, withItemAt: tempURL)
            } else {
                try fileManager.moveItem(at: tempURL, to: fileURL)
            }
        } catch {
            try? fileManager.removeItem(at: tempURL)
            return RecoveryRecordSave(mainSaved: false, generation: nil, backupIssue: nil,
                                      stampedState: stamped,
                                      failureReason: error.localizedDescription)
        }
        lastKnownGeneration = stamped.generation
        // Refresh the .bak mirror and verify it. A failure here does not
        // undo the main file: the user's new value is authoritative. It
        // is reported explicitly through `backupIssue`, never swallowed.
        var backupIssue: String?
        do {
            if simulateBackupFailure {
                throw NSError(domain: "RecoveryRecordStore", code: 3,
                              userInfo: [NSLocalizedDescriptionKey: "测试注入的备份失败"])
            }
            if fileManager.fileExists(atPath: backupURL.path) {
                try fileManager.removeItem(at: backupURL)
            }
            try fileManager.copyItem(at: fileURL, to: backupURL)
            let mirrored = try JSONDecoder().decode(RecoveryInputsState.self, from: Data(contentsOf: backupURL))
            guard mirrored == stamped else {
                throw NSError(domain: "RecoveryRecordStore", code: 2,
                              userInfo: [NSLocalizedDescriptionKey: "备份重读与已保存内容不一致"])
            }
        } catch {
            // Remove the stale mirror so it can never be mistaken for a
            // restore source. If even the removal fails, say so.
            if fileManager.fileExists(atPath: backupURL.path),
               (try? fileManager.removeItem(at: backupURL)) == nil {
                backupIssue = "本地恢复记录备份更新失败，且旧备份未能删除"
            } else {
                backupIssue = "本地恢复记录备份更新失败"
            }
        }
        if !exclusionVerified {
            let exclusionIssue = "本地恢复记录备份排除设置未生效"
            backupIssue = backupIssue.map { $0 + "；" + exclusionIssue } ?? exclusionIssue
        }
        return RecoveryRecordSave(mainSaved: true, generation: stamped.generation,
                                  backupIssue: backupIssue, stampedState: stamped,
                                  failureReason: nil)
    }

    /// Make the directory excluded from backup, and verify the exclusion
    /// by reading it back. The ratings are still saved locally when
    /// verification fails; only the backup exclusion is unverified.
    private func ensurePrivateDirectory() -> Bool {
        try? FileManager.default.createDirectory(at: directoryURL,
                                                 withIntermediateDirectories: true)
        var url = directoryURL
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
        return (try? url.resourceValues(forKeys: [.isExcludedFromBackupKey]))?.isExcludedFromBackup == true
    }
}
