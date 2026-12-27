import PocketShelfCore
import SwiftUI

enum Destination: String, CaseIterable, Identifiable {
    case search = "Search", purchased = "Purchased", downloads = "Downloads"

    var id: Self { self }
    var symbol: String {
        switch self {
        case .search: "magnifyingglass"
        case .purchased: "bag"
        case .downloads: "arrow.down.circle"
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var model: AppModel
    @State private var destination: Destination? = .search

    var body: some View {
        MainLayout(destination: $destination)
            .sheet(isPresented: $model.isSigningIn) {
                Group {
                    if let engine = model.engine { SignInView(engine: engine) } else { EngineNeededView() }
                }
                .environmentObject(model)
            }
            .alert(isPresented: Binding(get: { model.alertMessage != nil }, set: { if !$0 { model.alertMessage = nil } })) {
                Alert(title: Text("Something went wrong"), message: Text(verbatim: model.alertMessage ?? ""))
            }
    }
}

struct MainLayout: View {
    @Binding var destination: Destination?

    var body: some View {
        if #available(macOS 13, *) {
            NavigationSplitView {
                VStack(spacing: 0) {
                    List(Destination.allCases, selection: $destination) { SidebarLabel(destination: $0) }
                    AccountFooter()
                }
                .navigationSplitViewColumnWidth(min: 180, ideal: 200)
            } detail: {
                DetailView(destination: destination ?? .search)
            }
        } else {
            NavigationView {
                VStack(spacing: 0) {
                    List(Destination.allCases) { item in
                        NavigationLink(destination: DetailView(destination: item), tag: item, selection: $destination) {
                            SidebarLabel(destination: item)
                        }
                    }
                    .listStyle(SidebarListStyle())
                    AccountFooter()
                }
                .frame(minWidth: 180)
                DetailView(destination: .search)
            }
        }
    }
}

struct SidebarLabel: View {
    @EnvironmentObject private var model: AppModel
    let destination: Destination

    var body: some View {
        HStack {
            Label(destination.rawValue, systemImage: destination.symbol)
            Spacer()
            if destination == .downloads && !model.jobs.isEmpty {
                Text("\(model.jobs.count)").foregroundColor(.secondary)
            }
        }
    }
}

struct DetailView: View {
    @EnvironmentObject private var model: AppModel
    let destination: Destination

    var body: some View {
        VStack(spacing: 0) {
            if model.hasStarted && model.engine == nil { EngineBanner().padding(12) }
            switch destination {
            case .search: SearchView()
            case .purchased: PurchasedView()
            case .downloads: DownloadsView()
            }
        }
    }
}

struct AccountFooter: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack {
            if let account = model.account {
                Menu {
                    Button("Sign Out") { Task { await model.signOut() } }
                } label: {
                    Label(account.email, systemImage: "person.crop.circle.fill").lineLimit(1)
                }
                .menuStyle(BorderlessButtonMenuStyle())
            } else {
                Button { model.isSigningIn = true } label: { Label("Sign In", systemImage: "person.crop.circle") }
                    .buttonStyle(BorderlessButtonStyle())
                    .disabled(!model.hasStarted)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
    }
}

struct EngineBanner: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "shippingbox").font(.title2).foregroundColor(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("One more piece is needed to sign in and save app files").font(.headline)
                Text("PocketShelf uses ipatool, a free open-source tool, to talk to the App Store.")
                    .font(.callout).foregroundColor(.secondary)
                if #unavailable(macOS 12) {
                    Text("Current versions of ipatool are made for macOS 12 or later, so sign-in may not work on this Mac.")
                        .font(.callout).foregroundColor(.orange)
                }
            }
            Spacer()
            if model.isInstallingEngine {
                ProgressView().controlSize(.small)
                Text("Installing…").foregroundColor(.secondary)
            } else {
                Button("Install ipatool") { Task { await model.installEngine() } }.primaryButton()
            }
        }
        .padding(14)
        .glassPanel(cornerRadius: 16)
    }
}

struct EngineNeededView: View {
    @Environment(\.presentationMode) private var presentation

    var body: some View {
        VStack(spacing: 16) {
            EngineBanner()
            Button("Not Now") { presentation.wrappedValue.dismiss() }
                .keyboardShortcut(.cancelAction).secondaryButton()
        }
        .padding(20)
        .frame(width: 640)
    }
}
