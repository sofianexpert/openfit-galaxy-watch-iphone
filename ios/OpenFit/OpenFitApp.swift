import SwiftUI

@main
struct OpenFitApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environment(model)
                .onChange(of: scenePhase) { _, phase in if phase == .active { model.sync.startIfDue() } }
        }
    }
}
