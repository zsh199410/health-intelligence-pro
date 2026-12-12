import Foundation
import Combine
import HealthCore

/// Owns the update-center UI state (Build 26, P0). The only manifest
/// source in this build is the test fixture: no network, no production
/// host, no real installable artifact. Downloading means fetching the
/// fixture payload through local file reads and verifying
/// its SHA-256; sharing hands the verified file to the system share
/// sheet (LCsign is a share target there). This store never installs,
/// re-signs, or bypasses iOS signing.
@MainActor
final class UpdateCenterStore: ObservableObject {
    enum CheckState: Equatable {
        case idle
        case checking
        case upToDate(HealthUpdateManifest)
        case updateAvailable(HealthUpdateManifest)
        case failed(String)
    }

    enum DownloadState: Equatable {
        case idle
        case downloading(Double?)
        case verifying
        case verified(URL)
        case failed(String)
    }

    @Published private(set) var checkState: CheckState = .idle
    @Published private(set) var downloadState: DownloadState = .idle
    @Published private(set) var manifest: HealthUpdateManifest?
    @Published private(set) var isTestFixture = false
    @Published private(set) var lastCheckedAt: Date?

    private var lastCheckDate: Date?
    private var downloadTask: Task<Void, Never>?
    private var downloadID: UUID?

    var installedBuild: Int {
        Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0
    }

    var installedVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "未知"
    }

    var isChecking: Bool {
        if case .checking = checkState { return true }
        return false
    }

    /// Test-fixture check only in this build: no network, no production host.
    func checkUsingTestFixture() {
        guard !isChecking else { return }
        if let last = lastCheckDate, Date().timeIntervalSince(last) < 30 {
            checkState = .failed("检查过于频繁，请稍后再试。")
            return
        }
        lastCheckDate = Date()
        lastCheckedAt = Date()
        resetDownload()
        do {
            let (decoded, decision) = try UpdateChecker.check(
                manifestData: UpdateTestFixture.manifestJSON,
                trustedHosts: UpdateTestFixture.trustedHosts,
                installedBuild: installedBuild)
            manifest = decoded
            isTestFixture = true
            switch decision {
            case .upToDate:
                checkState = .upToDate(decoded)
            case .optionalUpdate:
                checkState = .updateAvailable(decoded)
            case .unsupportedInstalledBuild:
                checkState = .failed("当前安装版本过低，不支持此更新。请先安装受支持的版本。")
            }
        } catch {
            manifest = nil
            isTestFixture = false
            checkState = .failed("清单不可信：\(error.localizedDescription)")
        }
    }

    /// Downloads the test-fixture artifact through chunked local file reads, reports progress, then
    /// verifies SHA-256 against the manifest. Never installs anything.
    func downloadAndVerifyTestArtifact() {
        guard case .updateAvailable(let manifest) = checkState,
              isTestFixture, let expected = manifest.artifactSHA256 else { return }
        downloadTask?.cancel()
        let id = UUID(); downloadID = id
        downloadState = .downloading(nil)
        downloadTask = Task {
            do {
                let sourceURL = try writeFixturePayloadToTemporaryFile()
                defer { try? FileManager.default.removeItem(at: sourceURL) }
                // This is a local test fixture, not an HTTP download. FileHandle
                // has deterministic file semantics; URLSession file-URL byte
                // streaming depends on platform URL protocol implementations.
                let handle = try FileHandle(forReadingFrom: sourceURL)
                defer { try? handle.close() }
                let size = try handle.seekToEnd(); try handle.seek(toOffset: 0)
                var data = Data()
                while let chunk = try handle.read(upToCount: 1024), !chunk.isEmpty {
                    try Task.checkCancellation()
                    guard downloadID == id else { return }
                    data.append(chunk)
                    if size > 0 { downloadState = .downloading(Double(data.count) / Double(size)) }
                    await Task.yield()
                }
                try Task.checkCancellation()
                guard downloadID == id else { return }
                downloadState = .verifying
                guard UInt64(data.count) == size,
                      UpdateIntegrity.verify(data: data, expectedSHA256: expected) else {
                    downloadState = .failed("完整性校验失败：下载内容与清单摘要不一致，已拒绝使用。")
                    return
                }
                let destination = FileManager.default.temporaryDirectory
                    .appendingPathComponent("health-update-test-artifact.bin")
                try data.write(to: destination, options: [.atomic, .completeFileProtection])
                guard downloadID == id else { return }
                downloadState = .verified(destination)
            } catch is CancellationError {
                if downloadID == id { downloadState = .idle }
            } catch {
                if downloadID == id { downloadState = .failed("下载失败：\(error.localizedDescription)") }
            }
        }
    }

    func resetDownload() {
        downloadID = nil
        downloadTask?.cancel()
        downloadTask = nil
        downloadState = .idle
        for name in ["health-update-test-source.bin", "health-update-test-artifact.bin"] {
            try? FileManager.default.removeItem(
                at: FileManager.default.temporaryDirectory.appendingPathComponent(name))
        }
    }

    private func writeFixturePayloadToTemporaryFile() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("health-update-test-source-\(UUID().uuidString).bin")
        try UpdateTestFixture.artifactData().write(to: url, options: .atomic)
        return url
    }
}
