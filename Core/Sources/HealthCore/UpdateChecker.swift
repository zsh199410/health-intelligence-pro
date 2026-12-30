import Foundation
import CryptoKit

/// Update-check logic. The production source is the owner's NAS version
/// file (Build 56): {"build":N,"notes":"...","file":"....ipa"} served from
/// ppg.vip668.xin with the app's existing report key. No silent install,
/// no re-signing: the user shares the downloaded IPA to their signing tool.
public enum UpdateChecker {
    public static let productionTrustedHosts: Set<String> = ["ppg.vip668.xin"]

    public static func check(
        manifestData: Data,
        trustedHosts: Set<String>,
        installedBuild: Int
    ) throws -> (manifest: HealthUpdateManifest, decision: HealthUpdateManifest.UpdateDecision) {
        let manifest = try HealthUpdateManifest.decodeAndValidate(manifestData, trustedHosts: trustedHosts)
        return (manifest, manifest.decision(forInstalledBuild: installedBuild))
    }
}

/// NAS version.json payload published alongside each unsigned IPA.
public struct NASUpdateVersion: Codable, Equatable, Sendable {
    public let build: Int
    public let notes: String
    public let file: String

    public init?(build: Int, notes: String, file: String) {
        guard build > 0, file.hasSuffix(".ipa"), !file.contains("/"),
              !file.contains(".."), !notes.isEmpty else { return nil }
        self.build = build
        self.notes = notes
        self.file = file
    }

    public static func decode(_ data: Data) -> NASUpdateVersion? {
        guard let decoded = try? JSONDecoder().decode(NASUpdateVersion.self, from: data),
              NASUpdateVersion(build: decoded.build, notes: decoded.notes, file: decoded.file) != nil
        else { return nil }
        return decoded
    }

    public func isNewer(thanInstalledBuild installedBuild: Int) -> Bool {
        build > installedBuild
    }
}

public enum UpdateIntegrity {
    @available(macOS 10.15, iOS 13.0, watchOS 6.0, tvOS 13.0, *)
    public static func sha256Hex(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    @available(macOS 10.15, iOS 13.0, watchOS 6.0, tvOS 13.0, *)
    public static func verify(data: Data, expectedSHA256: String) -> Bool {
        sha256Hex(of: data).lowercased() == expectedSHA256.lowercased()
    }
}
