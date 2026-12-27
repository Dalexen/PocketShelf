import PocketShelfCore
import SwiftUI

struct AppRow: View {
    @EnvironmentObject private var model: AppModel
    let app: StoreApp

    var body: some View {
        HStack(spacing: 12) {
            AppIcon(url: app.artworkURL)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: app.name).font(.headline).lineLimit(1)
                if !app.developer.isEmpty {
                    Text(verbatim: app.developer).foregroundColor(.secondary).lineLimit(1)
                }
                AppFacts(runsOnMac: app.runsOnMac, version: app.version, sizeBytes: app.sizeBytes)
            }
            Spacer(minLength: 12)
            if let job = model.job(for: app.id) {
                JobActions(job: job)
            } else {
                IdleActions(app: app)
            }
        }
        .padding(.vertical, 6)
        .contextMenu { ShowInAppStoreButton(id: app.id) }
    }
}

struct AppFacts: View {
    let runsOnMac: Bool?
    let version: String
    let sizeBytes: Int64?

    var body: some View {
        HStack(spacing: 10) {
            switch runsOnMac {
            case true?:
                Label("Installs on Mac", systemImage: "checkmark.circle.fill").foregroundColor(.green)
            case false?:
                Label("Download only", systemImage: "xmark.circle")
                    .help("The developer doesn't offer this app on Mac, so macOS won't install it.")
            case nil:
                Label("No longer listed", systemImage: "questionmark.circle")
            }
            if !version.isEmpty { Text("Version \(version)") }
            if let sizeBytes { Text(verbatim: ByteCountFormatter.string(fromByteCount: sizeBytes, countStyle: .file)) }
        }
        .font(.caption)
        .foregroundColor(.secondary)
        .lineLimit(1)
    }
}

struct ShowInAppStoreButton: View {
    @EnvironmentObject private var model: AppModel
    let id: Int

    var body: some View {
        Button("Show in App Store") { model.showInAppStore(id: id) }
    }
}

/// Open or Get, for an app with no download in progress.
struct IdleActions: View {
    @EnvironmentObject private var model: AppModel
    let app: StoreApp
    @State private var isInstalled = false

    var body: some View {
        HStack {
            if isInstalled {
                Button("Open") { model.open(bundleID: app.bundleID) }
            } else {
                if !app.isFree { Text(verbatim: app.formattedPrice).foregroundColor(.secondary) }
                Button(app.runsOnMac == true ? "Get" : "Download") { model.get(app) }
                    .help(app.isFree
                        ? "Adds this free app to your account if needed, then downloads it"
                        : "Downloads this app if your account already owns it. Nothing is ever charged here.")
            }
        }
        .onAppear { isInstalled = Installer.installedURL(bundleID: app.bundleID) != nil }
    }
}

/// Progress, the finished state, or what went wrong.
struct JobActions: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var job: DownloadJob

    var body: some View {
        HStack {
            switch job.state {
            case .downloading(let fraction):
                JobProgress(fraction: fraction)
                IconButton(title: "Cancel Download", symbol: "xmark.circle.fill") { job.task?.cancel() }
            case .installing:
                ProgressView().controlSize(.small)
                Text("Installing…").foregroundColor(.secondary)
                IconButton(title: "Stop Waiting", symbol: "xmark.circle.fill") { job.task?.cancel() }
            case .failed(let message):
                FailedActions(message: message, app: job.app)
            case .downloaded where job.app.runsOnMac == true:
                Button("Install") { model.get(job.app) }
            case .downloaded:
                Button("Show in Finder") { model.showInFinder(job) }
            case .installed:
                Button("Open") { model.open(bundleID: job.app.bundleID) }
            }
        }
    }
}

struct JobProgress: View {
    let fraction: Double?

    var body: some View {
        if let fraction, fraction < 1 {
            ProgressView(value: fraction).frame(width: 110)
            Text(verbatim: "\(Int(fraction * 100))%").font(Font.body.monospacedDigit()).foregroundColor(.secondary)
        } else {
            ProgressView().controlSize(.small)
            Text(fraction == nil ? "Starting…" : "Finishing…").foregroundColor(.secondary)
        }
    }
}

struct FailedActions: View {
    @EnvironmentObject private var model: AppModel
    let message: String
    let app: StoreApp

    var body: some View {
        HStack {
            Text(verbatim: message)
                .font(.caption).foregroundColor(.red)
                .multilineTextAlignment(.trailing)
                .lineLimit(3).frame(maxWidth: 230, alignment: .trailing)
                .help(message)
            VStack {
                Button("Try Again") { model.get(app) }
                ShowInAppStoreButton(id: app.id).buttonStyle(LinkButtonStyle()).font(.caption)
            }
        }
    }
}
