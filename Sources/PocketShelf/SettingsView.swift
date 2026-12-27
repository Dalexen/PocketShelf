import PocketShelfCore
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage("country") private var country = ""
    @AppStorage("enginePath") private var enginePath = ""

    private static let regions = Locale.isoRegionCodes
        .map { (id: $0, name: Locale.current.localizedString(forRegionCode: $0) ?? $0) }
        .sorted { $0.name.localizedCompare($1.name) == .orderedAscending }

    var body: some View {
        Form {
            Picker("App Store region:", selection: $country) {
                Text("Same as this Mac").tag("")
                Divider()
                ForEach(Self.regions, id: \.id) { Text(verbatim: $0.name).tag($0.id) }
            }
            Text("Choose the region your Apple Account belongs to, or downloads may fail.")
                .font(.caption).foregroundColor(.secondary)
            TextField("Found automatically", text: $enginePath, onCommit: { Task { await model.start() } })
            Text("Location of ipatool. Leave this empty unless you installed it somewhere unusual.")
                .font(.caption).foregroundColor(.secondary)
        }
        .padding(20)
        .frame(width: 460)
    }
}
