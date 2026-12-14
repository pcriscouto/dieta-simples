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
                // O único endereço é o do toque numa Atividade ao Vivo.
                .onOpenURL { _ in delegate.reminders.openToday() }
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
        model = AppModel(folder: Launch.folder, now: Launch.now)
        super.init()
        reminders.model = model
        // Outros efeitos, como um widget, entram aqui.
        model.observe { reminders.follow($0) }
    }

    func application(
        _ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        Launch.prepare()
        reminders.start()
        return true
    }
}
