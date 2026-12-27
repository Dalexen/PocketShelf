import CryptoKit
import Foundation
import Testing
@testable import PocketShelfCore

@Suite struct EngineInstallerTests {
    /// Lays out a pretend GitHub release on disk and installs from it.
    private func install(tampered: Bool) async throws -> (installed: String?, folder: URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("PocketShelfRelease-\(UUID().uuidString)")
        try FileManager.default.createDirectory(
            at: folder.appendingPathComponent("bin"), withIntermediateDirectories: true)
        try Data("engine".utf8).write(to: folder.appendingPathComponent("bin/ipatool-9-macos-arm64"))
        let archive = folder.appendingPathComponent("ipatool-9-macos-arm64.tar.gz")
        #expect(try await runTool(
            URL(fileURLWithPath: "/usr/bin/tar"), ["-czf", archive.path, "-C", folder.path, "bin"]).status == 0)
        let hash = SHA256.hash(data: try Data(contentsOf: archive)).map { String(format: "%02x", $0) }.joined()
        let sum = folder.appendingPathComponent("ipatool-9-macos-arm64.tar.gz.sha256sum")
        try Data(((tampered ? String(repeating: "0", count: 64) : hash) + "\n").utf8).write(to: sum)
        let assets = [archive, sum].map { ["name": $0.lastPathComponent, "browser_download_url": $0.absoluteString] }
        let release = folder.appendingPathComponent("latest.json")
        try JSONSerialization.data(withJSONObject: ["assets": assets]).write(to: release)

        let destination = folder.appendingPathComponent("installed/ipatool")
        let installer = EngineInstaller(destination: destination, latestRelease: release)
        do {
            try await installer.installDirectly()
            try await installer.installDirectly()  // Updating over an existing copy works too.
        } catch let error as EngineError {
            guard tampered, error.localizedDescription.contains("checksum") else { throw error }
        }
        if !tampered { #expect(FileManager.default.isExecutableFile(atPath: destination.path)) }
        return (try? String(contentsOf: destination, encoding: .utf8), folder)
    }

    @Test func installsAVerifiedRelease() async throws {
        let result = try await install(tampered: false)
        defer { try? FileManager.default.removeItem(at: result.folder) }
        #expect(result.installed == "engine")
    }

    @Test func discardsATamperedDownload() async throws {
        let result = try await install(tampered: true)
        defer { try? FileManager.default.removeItem(at: result.folder) }
        #expect(result.installed == nil)
    }
}
