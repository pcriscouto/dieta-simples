import ChatGPT
import DietApplication
import DietExchange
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
                .environment(delegate.chatGPT)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .background { delegate.model.flush() }
                    guard phase == .active else { return }
                    delegate.model.refresh()
                    delegate.chatGPT.load()
                    delegate.reminders.clearDelivered()
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                    delegate.chatGPT.resumeSignIn()
                }
                // O único endereço é o do toque num widget ou numa Atividade ao Vivo.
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
    private let widgets: WidgetFeed
    let model: AppModel
    let chatGPT = Launch.chatGPT

    override init() {
        let reminders = ReminderCenter()
        self.reminders = reminders
        model = AppModel(folder: Launch.folder, now: Launch.now, fetchProduct: Launch.fetchProduct, complete: MacroFiller.fill)
        let widgets = WidgetFeed(model: model)
        self.widgets = widgets
        super.init()
        reminders.model = model
        // Outros efeitos entram aqui.
        model.observe { reminders.follow($0) }
        if !Launch.isTest { model.observe { widgets.follow($0) } }
    }

    func application(
        _ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        Launch.prepare()
        reminders.start()
        widgets.start()
        return true
    }
}
