import AppKit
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
        .contextMenu {
            ShowInAppStoreButton(id: app.id)
            Button("Save App File") { model.save(app) }
        }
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
                Label("Available for Mac", systemImage: "checkmark.circle.fill").foregroundColor(.green)
            case false?:
                Label("Won't open on Mac", systemImage: "xmark.circle")
                    .help("The developer doesn't offer this app on Mac. You can save its file, but macOS won't open it.")
            case nil:
                Label("No longer listed", systemImage: "questionmark.circle")
                    .help("This app isn't in the App Store for your region. You can try saving its file, but macOS won't open it.")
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

/// What you can do with an app that has no download in progress.
struct IdleActions: View {
    let app: StoreApp

    var body: some View {
        HStack {
            if !app.isFree { Text(verbatim: app.formattedPrice).foregroundColor(.secondary) }
            if app.runsOnMac == true { MacAppButton(app: app) } else { SaveFileActions(app: app) }
        }
    }
}

/// Mac copies come from the App Store, because macOS only opens those.
struct MacAppButton: View {
    @EnvironmentObject private var model: AppModel
    let app: StoreApp
    @State private var isInstalled = false

    var body: some View {
        Group {
            if isInstalled {
                Button("Open") { model.open(app) }
            } else {
                Button("Get") { model.showInAppStore(id: app.id) }.help("Opens this app's page in the App Store")
            }
        }
        .onAppear(perform: refresh)
        // Catches installs and removals made while another app was in front.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    private func refresh() { isInstalled = AppModel.installedURL(bundleID: app.bundleID) != nil }
}

struct SaveFileActions: View {
    @EnvironmentObject private var model: AppModel
    let app: StoreApp

    var body: some View {
        if AppModel.iPhoneMirroringURL != nil {
            IconButton(title: "Open iPhone Mirroring to use iPhone apps from your iPhone", symbol: "iphone") {
                model.openIPhoneMirroring()
            }
        }
        Button("Save File") { model.save(app) }
            .help(app.isFree
                ? "Saves a copy that won't open on this Mac. Adds this free app to your account if needed."
                : "Saves a copy that won't open on this Mac, if your account already owns the app. Nothing is ever charged here.")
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
            case .failed(let message):
                FailedActions(message: message, app: job.app)
            case .saved:
                Button("Show in Finder") { model.showInFinder(job) }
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
                Button("Try Again") { model.save(app) }
                ShowInAppStoreButton(id: app.id).buttonStyle(LinkButtonStyle()).font(.caption)
            }
        }
    }
}
