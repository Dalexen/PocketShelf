import PocketShelfCore
import SwiftUI

@MainActor
final class PurchasedModel: ObservableObject {
    @Published private(set) var apps: [StoreApp] = [] { didSet { updateVisible() } }
    @Published private(set) var visible: [StoreApp] = []
    @Published private(set) var isLoading = false
    @Published private(set) var hasMore = true
    @Published private(set) var error: String?
    @Published var filter = "" { didSet { updateVisible() } }
    private var nextPage = 1
    private var loadedAccount: Account?

    /// Loads once per account, however often the screen appears.
    func loadIfNeeded(for account: Account, with engine: Engine) async {
        guard loadedAccount != account else { return }
        loadedAccount = account
        await reload(with: engine)
    }

    func reload(with engine: Engine) async {
        apps = []
        nextPage = 1
        hasMore = true
        await loadMore(with: engine)
    }

    func loadMore(with engine: Engine) async {
        guard !isLoading, hasMore else { return }
        isLoading = true
        error = nil
        defer { isLoading = false }
        do {
            let page = try await engine.ownedApps(page: nextPage)
            // The purchase list has no artwork or Mac availability; the catalogue does.
            let details = try await Catalog().lookup(ids: page.apps.map(\.id), country: AppModel.country)
            let byID = Dictionary(details.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            let known = Set(apps.map(\.id))
            apps += page.apps.filter { !known.contains($0.id) }.map { byID[$0.id] ?? $0 }
            hasMore = page.rawCount > 0 && nextPage * 100 < page.totalCount
            nextPage += 1
        } catch is CancellationError {
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func updateVisible() {
        visible = filter.isEmpty ? apps : apps.filter { $0.name.localizedStandardContains(filter) }
    }
}

struct PurchasedView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var purchased = PurchasedModel()

    var body: some View {
        Group {
            if let engine = model.engine, let account = model.account {
                PurchasedList(purchased: purchased, engine: engine)
                    .onAppear { Task { await purchased.loadIfNeeded(for: account, with: engine) } }
            } else {
                EmptyState(
                    "Sign in to see your apps", symbol: "person.crop.circle",
                    message: "Apps this Apple Account already owns appear here."
                ) {
                    Button("Sign In") { model.isSigningIn = true }.primaryButton()
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle("Purchased")
        .searchField("Filter loaded apps", text: $purchased.filter)
    }
}

struct PurchasedList: View {
    @ObservedObject var purchased: PurchasedModel
    let engine: Engine

    var body: some View {
        if purchased.apps.isEmpty && purchased.isLoading {
            ProgressView("Loading your apps…")
        } else if purchased.apps.isEmpty, let error = purchased.error {
            EmptyState("Couldn't load your apps", symbol: "exclamationmark.triangle", message: error) {
                Button("Try Again") { Task { await purchased.reload(with: engine) } }.secondaryButton()
            }
        } else if purchased.apps.isEmpty && !purchased.hasMore {
            EmptyState("No iPhone or iPad apps yet", symbol: "bag")
        } else {
            List {
                ForEach(purchased.visible) { AppRow(app: $0) }
                if purchased.hasMore || purchased.error != nil {
                    LoadMoreRow(isLoading: purchased.isLoading, error: purchased.error) {
                        Task { await purchased.loadMore(with: engine) }
                    }
                }
            }
        }
    }
}

struct LoadMoreRow: View {
    let isLoading: Bool
    let error: String?
    let load: () -> Void

    var body: some View {
        HStack {
            Spacer()
            if isLoading {
                ProgressView().controlSize(.small)
            } else {
                if let error { Text(verbatim: error).foregroundColor(.red) }
                Button("Load More", action: load)
            }
            Spacer()
        }
        .padding(8)
    }
}
