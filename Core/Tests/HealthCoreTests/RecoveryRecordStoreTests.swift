import XCTest
@testable import HealthCore

/// Fault-injection tests for the Build 31 persistence contract
/// (GPT 7301487284). Every test uses a fresh temporary directory as the
/// store's PrivateRecovery stand-in, so no user data is ever touched.
/// Real filesystem states drive every fault except the .bak refresh
/// failure, which uses the store's explicit test seam (`simulateBackupFailure`):
/// a stale backup cannot be produced deterministically through the public
/// filesystem API, while the real copy path is verified by the round-trip
/// test below.
final class RecoveryRecordStoreTests: XCTestCase {
    private var directory: URL!
    private var store: RecoveryRecordStore!

    override func setUp() {
        super.setUp()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        store = RecoveryRecordStore(directory: directory)
    }

    override func tearDown() {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path)
        try? FileManager.default.removeItem(at: directory)
        super.tearDown()
    }

    private func ratedState() -> RecoveryInputsState {
        RecoveryInputsState(
            sleepTargetMinutes: 480,
            energyRatings: ["2026-12-01": .init(value: 7, recordedAt: Date(timeIntervalSince1970: 1_796_000_000))],
            fatigueRatings: [:],
            workoutExertion: [UUID().uuidString: .init(value: 5, recordedAt: Date(timeIntervalSince1970: 1_796_000_100))],
            verifiedSleepDays: ["2026-12-01"],
            verifiedActivityDays: [])
    }

    private var mainURL: URL { directory.appendingPathComponent("inputs.json") }
    private var backupURL: URL { mainURL.appendingPathExtension("bak") }

    func testSaveThenLoadRoundTripWithVerifiedMirror() {
        let state = ratedState()
        let save = store.save(state)
        XCTAssertTrue(save.mainSaved)
        XCTAssertEqual(save.generation, 1)
        XCTAssertNil(save.backupIssue)
        XCTAssertEqual(save.stampedState, state.withGeneration(1))

        let mainData = try! Data(contentsOf: mainURL)
        let backupData = try! Data(contentsOf: backupURL)
        XCTAssertEqual(mainData, backupData)

        var reloaded = RecoveryRecordStore(directory: directory)
        let load = reloaded.load()
        XCTAssertEqual(load, .loaded(state: state.withGeneration(1), generation: 1))
    }

    func testGenerationIncrementsPerSave() {
        // One shared instance: ratedState() mints a fresh workout UUID on
        // every call, so a freshly built expectation can never equal the
        // saved state. Save and expect the same instance.
        let state = ratedState()
        _ = store.save(state)
        let second = store.save(state)
        XCTAssertEqual(second.generation, 2)
        var reloaded = RecoveryRecordStore(directory: directory)
        XCTAssertEqual(reloaded.load(), .loaded(state: state.withGeneration(2), generation: 2))
    }

    func testLegacyFileLoadsAsGenerationZeroAndFirstSaveStampsOne() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let legacyJSON = """
            {"sleepTargetMinutes":480,"energyRatings":{"2026-11-30":{"value":6,"recordedAt":1796000000}},"workoutExertion":{"11111111-1111-1111-1111-111111111111":5},"verifiedSleepDays":[],"verifiedActivityDays":[]}
            """
        try legacyJSON.data(using: .utf8)!.write(to: mainURL)
        let load = store.load()
        guard case .loaded(let state, let generation) = load else {
            return XCTFail("expected .loaded, got \(load)")
        }
        XCTAssertEqual(generation, 0)
        XCTAssertEqual(state.generation, 0)
        XCTAssertEqual(state.workoutExertion["11111111-1111-1111-1111-111111111111"]?.value, 5)
        XCTAssertNil(state.workoutExertion["11111111-1111-1111-1111-111111111111"]?.recordedAt)

        let save = store.save(state)
        XCTAssertTrue(save.mainSaved)
        XCTAssertEqual(save.generation, 1)
        var reloaded = RecoveryRecordStore(directory: directory)
        guard case .loaded(let restamped, _) = reloaded.load() else {
            return XCTFail("expected .loaded after re-save")
        }
        XCTAssertEqual(restamped.generation, 1)
        XCTAssertNil(restamped.workoutExertion["11111111-1111-1111-1111-111111111111"]?.recordedAt)
    }

    func testDeletedRecordIsNeverResurrectedFromBackup() {
        var withRating = ratedState()
        _ = store.save(withRating)
        // Delete the energy rating and persist the deletion.
        withRating.energyRatings.removeAll()
        let deletion = store.save(withRating)
        XCTAssertTrue(deletion.mainSaved)
        XCTAssertEqual(deletion.generation, 2)

        // Crash simulation 1: the main file is corrupted afterwards.
        // Load must report corruption, never the deleted rating.
        try! "garbage".data(using: .utf8)!.write(to: mainURL)
        var reloaded = RecoveryRecordStore(directory: directory)
        XCTAssertEqual(reloaded.load(), .corrupted)

        // Crash simulation 2: the main file is gone. Load reports the
        // missing main file and the presence of a backup, but restores
        // nothing — the deleted rating stays deleted.
        try! FileManager.default.removeItem(at: mainURL)
        reloaded = RecoveryRecordStore(directory: directory)
        XCTAssertEqual(reloaded.load(), .mainMissing(backupPresent: true))
    }

    func testRestartLoadsSameState() {
        // Same shared-instance rule as testGenerationIncrementsPerSave:
        // a fresh ratedState() carries a different workout UUID.
        let state = ratedState()
        _ = store.save(state)
        var restarted = RecoveryRecordStore(directory: directory)
        XCTAssertEqual(restarted.load(), .loaded(state: state.withGeneration(1), generation: 1))
    }

    func testSaveFailsExplicitlyInReadOnlyDirectory() throws {
        // Same shared-instance rule: the reload expectation must be the
        // state that was actually saved, not a freshly minted one.
        let state = ratedState()
        _ = store.save(state)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path) }
        var changed = ratedState()
        changed.energyRatings.removeAll()
        let save = store.save(changed)
        XCTAssertFalse(save.mainSaved)
        XCTAssertNotNil(save.failureReason)

        // The previously saved state is still on disk, unchanged.
        var reloaded = RecoveryRecordStore(directory: directory)
        XCTAssertEqual(reloaded.load(), .loaded(state: state.withGeneration(1), generation: 1))
    }

    func testBackupRefreshFailureIsReportedWhileMainSaveStands() {
        _ = store.save(ratedState())
        store.simulateBackupFailure = true
        var changed = ratedState()
        changed.energyRatings.removeAll()
        let save = store.save(changed)
        XCTAssertTrue(save.mainSaved)
        XCTAssertEqual(save.generation, 2)
        XCTAssertNotNil(save.backupIssue)

        // The main file holds the new (deleted) state; load returns it.
        var reloaded = RecoveryRecordStore(directory: directory)
        XCTAssertEqual(reloaded.load(), .loaded(state: changed.withGeneration(2), generation: 2))
    }

    func testLockedFileIsDistinguishedFromCorruption() throws {
        _ = store.save(ratedState())
        try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: mainURL.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: mainURL.path) }
        var reloaded = RecoveryRecordStore(directory: directory)
        XCTAssertEqual(reloaded.load(), .locked)

        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: mainURL.path)
        try "garbage".data(using: .utf8)!.write(to: mainURL)
        reloaded = RecoveryRecordStore(directory: directory)
        XCTAssertEqual(reloaded.load(), .corrupted)
    }

    func testLockedReadErrorClassifier() {
        let locked = NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoPermissionError, userInfo: nil)
        XCTAssertTrue(RecoveryRecordStore.isLockedReadError(locked))
        let posixLocked = NSError(domain: NSPOSIXErrorDomain, code: 13, userInfo: nil)
        XCTAssertTrue(RecoveryRecordStore.isLockedReadError(posixLocked))
        let missing = NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoSuchFileError, userInfo: nil)
        XCTAssertFalse(RecoveryRecordStore.isLockedReadError(missing))
        let corrupt = NSError(domain: NSCocoaErrorDomain, code: NSFileReadCorruptFileError, userInfo: nil)
        XCTAssertFalse(RecoveryRecordStore.isLockedReadError(corrupt))
    }

    func testEmptyDirectoryLoadsEmpty() {
        XCTAssertEqual(store.load(), .empty)
    }
}

private extension RecoveryInputsState {
    func withGeneration(_ generation: Int) -> RecoveryInputsState {
        var copy = self
        copy.generation = generation
        return copy
    }
}
