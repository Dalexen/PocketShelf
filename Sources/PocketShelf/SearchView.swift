import PocketShelfCore
import SwiftUI

@MainActor
final class SearchModel: ObservableObject {
    enum Phase: Equatable { case idle, loading, loaded, failed(String) }

    @Published var term = ""
    @Published var family = DeviceFamily.iPhone
    @Published var macOnly = true { didSet { updateVisible() } }
    @Published private(set) var phase = Phase.idle
    @Published private(set) var visible: [StoreApp] = []
    @Published private(set) var hiddenCount = 0
    private var results: [StoreApp] = [] { didSet { updateVisible() } }
    private var task: Task<Void, Never>?

    func search() {
        task?.cancel()
        let term = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else {
            results = []
            phase = .idle
            return
        }
        phase = .loading
        task = Task {
            do {
                let found = try await Catalog().search(term, family: family, country: AppModel.country)
                guard !Task.isCancelled else { return }
                results = found
                phase = .loaded
            } catch {
                guard !Task.isCancelled else { return }
                phase = .failed(error.localizedDescription)
            }
        }
    }

    private func updateVisible() {
        visible = macOnly ? results.filter { $0.runsOnMac == true } : results
        hiddenCount = results.count - visible.count
    }
}

struct SearchView: View {
    @StateObject private var search = SearchModel()

    var body: some View {
        SearchResults(search: search)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .navigationTitle("Search")
            .searchField("iPhone and iPad apps", text: $search.term) { search.search() }
            .onChange(of: search.family) { _ in search.search() }
            .toolbar {
                ToolbarItem {
                    Picker("Device", selection: $search.family) {
                        ForEach(DeviceFamily.allCases) { Text(verbatim: $0.rawValue).tag($0) }
                    }
                    .pickerStyle(SegmentedPickerStyle())
                }
                ToolbarItem {
                    Toggle(isOn: $search.macOnly) { Label("Available for Mac", systemImage: "laptopcomputer") }
                        .help("Only show apps their developers offer on Mac")
                }
            }
    }
}

struct SearchResults: View {
    @ObservedObject var search: SearchModel

    var body: some View {
        switch search.phase {
        case .idle:
            EmptyState(
                "Find an app", symbol: "magnifyingglass",
                message: "Search the App Store for iPhone and iPad apps, then press Return.")
        case .loading:
            ProgressView()
        case .failed(let message):
            EmptyState("Search failed", symbol: "exclamationmark.triangle", message: message) {
                Button("Try Again") { search.search() }.secondaryButton()
            }
        case .loaded where search.visible.isEmpty && search.hiddenCount > 0:
            EmptyState(
                "No apps to show", symbol: "laptopcomputer",
                message: "\(search.hiddenCount) matching apps aren't offered on Mac by their developers."
            ) {
                Button("Show Them Anyway") { search.macOnly = false }.secondaryButton()
            }
        case .loaded where search.visible.isEmpty:
            EmptyState("No apps to show", symbol: "questionmark.circle", message: "Check the spelling or try another name.")
        case .loaded:
            List(search.visible) { AppRow(app: $0) }
        }
    }
}
