import DietApplication
import SwiftUI

@main
struct DietaSimplesApp: App {
    @State private var model = AppModel(folder: .applicationSupportDirectory.appending(path: "Dieta"))
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(model.photos)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { model.refresh() }
                }
                .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                    model.refresh()
                }
        }
    }
}
