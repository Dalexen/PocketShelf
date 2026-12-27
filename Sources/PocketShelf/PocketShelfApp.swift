import PocketShelfCore
import SwiftUI

@main
struct PocketShelfApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("PocketShelf") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 720, idealWidth: 940, minHeight: 460, idealHeight: 640)
                .onAppear { Task { await model.startIfNeeded() } }
        }
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandGroup(replacing: .help) {
                Link("PocketShelf on GitHub", destination: URL(string: "https://github.com/Dalexen/PocketShelf")!)
            }
        }

        Settings { SettingsView().environmentObject(model) }
    }
}
