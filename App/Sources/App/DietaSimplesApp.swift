import DietApplication
import SwiftUI

@main
struct DietaSimplesApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(delegate.model)
                .environment(delegate.model.photos)
                .environment(delegate.reminders)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .background { delegate.model.flush() }
                    guard phase == .active else { return }
                    delegate.model.refresh()
                    delegate.reminders.clearDelivered()
                }
                .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
                    delegate.model.refresh()
                }
        }
    }
}

/// Existe para que uma resposta a um aviso funcione sem abrir nenhuma tela.
final class AppDelegate: NSObject, UIApplicationDelegate {
    let reminders: ReminderCenter
    let model: AppModel

    override init() {
        let reminders = ReminderCenter()
        self.reminders = reminders
        model = AppModel(
            folder: .applicationSupportDirectory.appending(path: "Dieta"), remind: { reminders.replace(with: $0) })
        super.init()
        reminders.model = model
    }

    func application(
        _ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        reminders.start()
        return true
    }
}
