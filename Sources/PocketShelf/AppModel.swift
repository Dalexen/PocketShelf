import AppKit
import Combine
import PocketShelfCore

enum JobState: Equatable {
    case downloading(Double?)
    case saved
    case failed(String)

    var isActive: Bool {
        switch self {
        case .downloading: true
        case .saved, .failed: false
        }
    }
}

@MainActor
final class DownloadJob: ObservableObject, Identifiable {
    let app: StoreApp
    @Published var state: JobState = .downloading(nil)
    var package: URL?
    var task: Task<Void, Never>?

    nonisolated var id: Int { app.id }
    init(app: StoreApp) { self.app = app }
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var engine: Engine?
    @Published private(set) var account: Account?
    @Published private(set) var hasStarted = false
    @Published private(set) var jobs: [DownloadJob] = []
    @Published private(set) var isInstallingEngine = false
    @Published var isSigningIn = false
    @Published var alertMessage: String?

    let packagesFolder: URL

    init(packagesFolder: URL? = nil) {
        self.packagesFolder = packagesFolder
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("PocketShelf/Packages")
    }

    func startIfNeeded() async {
        if !hasStarted { await start() }
    }

    /// The App Store region used for search, as a two-letter code.
    static var country: String {
        let saved = UserDefaults.standard.string(forKey: "country") ?? ""
        return saved.isEmpty ? (Locale.current.regionCode ?? "US") : saved
    }

    func start() async {
        engine = Engine.locate(override: UserDefaults.standard.string(forKey: "enginePath"))
        do {
            account = try await engine?.account()
        } catch {
            alertMessage = error.localizedDescription
        }
        hasStarted = true
    }

    func installEngine() async {
        guard !isInstallingEngine else { return }
        isInstallingEngine = true
        defer { isInstallingEngine = false }
        do {
            try await EngineInstaller().install()
            await start()
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func signedIn(as account: Account) {
        self.account = account
        isSigningIn = false
    }

    func signOut() async {
        do {
            try await engine?.signOut()
            account = nil
        } catch {
            alertMessage = error.localizedDescription
        }
    }

    func job(for id: Int) -> DownloadJob? { jobs.first { $0.id == id } }

    /// Saves the app's package. It stays copy-protected, so macOS won't open it.
    func save(_ app: StoreApp) {
        guard let engine, account != nil else {
            isSigningIn = true
            return
        }
        if let existing = job(for: app.id) {
            guard !existing.state.isActive else { return }
            jobs.removeAll { $0.id == app.id }
        }
        let job = DownloadJob(app: app)
        jobs.insert(job, at: 0)
        job.task = Task {
            do {
                job.package = try await engine.download(app, to: packagesFolder) { fraction in
                    await MainActor.run { job.state = .downloading(fraction) }
                }
                job.state = .saved
            } catch is CancellationError {
                jobs.removeAll { $0 === job }
            } catch {
                job.state = .failed(error.localizedDescription)
            }
        }
    }

    /// Clears a finished job and moves its package to the Trash.
    func remove(_ job: DownloadJob) {
        guard !job.state.isActive else { return }
        if let package = job.package, FileManager.default.fileExists(atPath: package.path) {
            do {
                try FileManager.default.trashItem(at: package, resultingItemURL: nil)
            } catch {
                alertMessage = error.localizedDescription
                return
            }
        }
        jobs.removeAll { $0 === job }
    }

    func showPackagesFolder() {
        try? FileManager.default.createDirectory(at: packagesFolder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(packagesFolder)
    }

    func showInFinder(_ job: DownloadJob) {
        if let package = job.package { NSWorkspace.shared.activateFileViewerSelecting([package]) }
    }

    static func installedURL(bundleID: String) -> URL? {
        guard !bundleID.isEmpty,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    func open(_ app: StoreApp) {
        guard let url = Self.installedURL(bundleID: app.bundleID) else { return }
        Task {
            do {
                _ = try await NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
            } catch {
                alertMessage = "macOS couldn't open \(app.name). If PocketShelf 1.0 installed it, move it to the Trash and get it from the App Store instead."
            }
        }
    }

    /// Present on macOS 15 and later.
    static let iPhoneMirroringURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ScreenContinuity")

    func openIPhoneMirroring() {
        guard let url = Self.iPhoneMirroringURL else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func showInAppStore(id: Int) {
        guard let url = URL(string: "macappstore://apps.apple.com/app/id\(id)") else { return }
        NSWorkspace.shared.open(url)
    }
}
