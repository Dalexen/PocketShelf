import AppKit

/// Installs packages with macOS's own iOS App Installer, so Apple's signature,
/// ownership and Mac-availability checks all still apply.
@MainActor
public enum Installer {
    public enum Failure: LocalizedError {
        case installerMissing
        case notConfirmed
        public var errorDescription: String? {
            switch self {
            case .installerMissing:
                "This Mac doesn't have Apple's iOS App Installer. An Apple silicon Mac is required."
            case .notConfirmed:
                "macOS hasn't finished installing this app. If it showed an error, try the App Store instead."
            }
        }
    }

    public static func installedURL(bundleID: String) -> URL? {
        guard !bundleID.isEmpty,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    /// Opens the package and waits for macOS to register the installed app.
    public static func install(_ package: URL, bundleID: String, timeout: TimeInterval = 180) async throws {
        guard let installer = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.IPAInstaller") else {
            throw Failure.installerMissing
        }
        _ = try await NSWorkspace.shared.open(
            [package], withApplicationAt: installer, configuration: NSWorkspace.OpenConfiguration()
        )
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if installedURL(bundleID: bundleID) != nil { return }
            try await Task.sleep(nanoseconds: 1_000_000_000)
        }
        throw Failure.notConfirmed
    }
}
