import PocketShelfCore
import SwiftUI

struct DownloadsView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            if model.jobs.isEmpty {
                EmptyState(
                    "No downloads", symbol: "arrow.down.circle",
                    message: "App files you save in this session appear here. Get apps for this Mac from Search instead.")
            } else {
                List(model.jobs) { DownloadRow(job: $0) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Downloads")
        .toolbar {
            ToolbarItem {
                Button { model.showPackagesFolder() } label: { Label("Show Packages Folder", systemImage: "folder") }
                    .help("Show Packages Folder")
            }
        }
    }
}

struct DownloadRow: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var job: DownloadJob

    var body: some View {
        HStack {
            AppRow(app: job.app)
            IconButton(title: "Move Package to Trash", symbol: "trash") { model.remove(job) }
                .disabled(job.state.isActive)
        }
    }
}
