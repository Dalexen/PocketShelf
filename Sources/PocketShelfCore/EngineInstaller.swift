import CryptoKit
import Foundation

/// Installs the ipatool engine when the user asks for it: from Homebrew where
/// it has ready-made builds, otherwise straight from ipatool's own releases.
public struct EngineInstaller: Sendable {
    /// Where a directly downloaded engine lives.
    public static var directInstallURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PocketShelf/bin/ipatool")
    }

    let destination: URL
    let latestRelease: URL

    public init() {
        self.init(
            destination: Self.directInstallURL,
            latestRelease: URL(string: "https://api.github.com/repos/majd/ipatool/releases/latest")!)
    }

    init(destination: URL, latestRelease: URL) {
        self.destination = destination
        self.latestRelease = latestRelease
    }

    public func install() async throws {
        // Homebrew only has ready-made ipatool builds for macOS 15 and later.
        if #available(macOS 15, *), let brew = Self.homebrew {
            let result = try await runTool(brew, ["install", "ipatool"])
            guard result.status == 0 else {
                throw EngineError.failed("Homebrew couldn't install ipatool.\n\(result.log.suffix(400))")
            }
        } else {
            try await installDirectly()
        }
    }

    private static var homebrew: URL? {
        let path = "/opt/homebrew/bin/brew"
        return FileManager.default.isExecutableFile(atPath: path) ? URL(fileURLWithPath: path) : nil
    }

    func installDirectly() async throws {
        let release = try JSONDecoder().decode(Release.self, from: await fetch(latestRelease))
        guard let archive = release.assets.first(where: { $0.name.hasSuffix("-macos-arm64.tar.gz") }),
              let checksum = release.assets.first(where: { $0.name == archive.name + ".sha256sum" }) else {
            throw EngineError.failed("ipatool's latest release has no build for this Mac.")
        }
        let expected = String(decoding: try await fetch(checksum.url), as: UTF8.self).lowercased().prefix(64)
        let data = try await fetch(archive.url)
        let actual = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        guard expected.count == 64, actual == expected else {
            throw EngineError.failed("The ipatool download didn't match its checksum, so it was discarded.")
        }

        let files = FileManager.default
        let work = files.temporaryDirectory.appendingPathComponent("PocketShelf-\(UUID().uuidString)")
        try files.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: work) }
        let package = work.appendingPathComponent("ipatool.tar.gz")
        try data.write(to: package)
        let unpacked = work.appendingPathComponent("unpacked")
        try files.createDirectory(at: unpacked, withIntermediateDirectories: true)
        let tar = try await runTool(URL(fileURLWithPath: "/usr/bin/tar"), ["-xzf", package.path, "-C", unpacked.path])

        let contents = files.enumerator(at: unpacked, includingPropertiesForKeys: [.isRegularFileKey])?.allObjects as? [URL]
        let binary = contents?.first {
            $0.lastPathComponent.hasPrefix("ipatool")
                && (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }
        guard tar.status == 0, let binary else {
            throw EngineError.failed("The ipatool download couldn't be unpacked.")
        }
        try files.setAttributes([.posixPermissions: 0o755], ofItemAtPath: binary.path)
        try files.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        if files.fileExists(atPath: destination.path) {
            _ = try files.replaceItemAt(destination, withItemAt: binary)
        } else {
            try files.moveItem(at: binary, to: destination)
        }
    }

    private func fetch(_ url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.contents(of: url)
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 {
            throw EngineError.failed("GitHub returned an error (\(status)) while getting ipatool.")
        }
        return data
    }

    private struct Release: Decodable {
        struct Asset: Decodable {
            let name: String
            let url: URL
            enum CodingKeys: String, CodingKey { case name, url = "browser_download_url" }
        }
        let assets: [Asset]
    }
}
