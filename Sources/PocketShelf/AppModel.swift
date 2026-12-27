import AppKit
import Combine
import PocketShelfCore

enum JobState: Equatable {
    case downloading(Double?)
    case installing
    case installed
    /// Downloaded, but not installed on this Mac.
    case downloaded
    case failed(String)

    var isActive: Bool {
        switch self {
        case .downloading, .installing: true
        case .installed, .downloaded, .failed: false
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

    func get(_ app: StoreApp) {
        guard let engine, account != nil else {
            isSigningIn = true
            return
        }
        if let existing = job(for: app.id) {
            guard !existing.state.isActive else { return }
            if existing.package != nil, app.runsOnMac == true {
                install(existing)
                return
            }
            jobs.removeAll { $0.id == app.id }
        }
        let job = DownloadJob(app: app)
        jobs.insert(job, at: 0)
        job.task = Task {
            do {
                job.package = try await engine.download(app, to: packagesFolder) { fraction in
                    await MainActor.run { job.state = .downloading(fraction) }
                }
                if app.runsOnMac == true {
                    await runInstall(job)
                } else {
                    job.state = .downloaded
                }
            } catch is CancellationError {
                jobs.removeAll { $0 === job }
            } catch {
                job.state = .failed(error.localizedDescription)
            }
        }
    }

    func install(_ job: DownloadJob) {
        job.task = Task { await runInstall(job) }
    }

    private func runInstall(_ job: DownloadJob) async {
        guard let package = job.package else { return }
        job.state = .installing
        do {
            try await Installer.install(package, bundleID: job.app.bundleID)
            job.state = .installed
        } catch is CancellationError {
            job.state = .downloaded
        } catch {
            job.state = .failed(error.localizedDescription)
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

    func open(bundleID: String) {
        guard let url = Installer.installedURL(bundleID: bundleID) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func showInAppStore(id: Int) {
        guard let url = URL(string: "macappstore://apps.apple.com/app/id\(id)") else { return }
        NSWorkspace.shared.open(url)
    }
}
