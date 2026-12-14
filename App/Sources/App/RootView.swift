import DietApplication
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(ReminderCenter.self) private var reminders
    @State private var tab = AppTab.today
    @State private var isImporting = false

    var body: some View {
        @Bindable var model = model
        Group {
            if model.diet == nil {
                WelcomeView { isImporting = true }
            } else {
                screen.safeAreaInset(edge: .bottom, spacing: 0) { TabBar(selection: $tab) }
            }
        }
        .background(Color.ground)
        .tint(.leaf)
        .foregroundStyle(.ink)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .fullScreenCover(isPresented: $isImporting) {
            ImportView { tab = .today }
        }
        .task(id: model.diet?.source) {
            // As de hoje primeiro: são as que aparecem ao abrir.
            let today = model.todayOverview?.meals.map(\.option) ?? []
            await model.photos.preload(today + (model.diet?.dishes ?? []))
        }
        .onChange(of: reminders.openings) { tab = .today }
        .alert(
            model.notice?.title ?? "", isPresented: Binding { model.notice != nil } set: { if !$0 { model.notice = nil } },
            presenting: model.notice
        ) { notice in
            if notice == .startedOver || notice == .recovered {
                Button("Entendi") {}
            } else {
                // Depois de fechar este alerta, para que uma nova falha apareça.
                Button("Tentar de novo") { Task { model.retry() } }
            }
        } message: {
            Text($0.message)
        }
    }

    @ViewBuilder private var screen: some View {
        switch tab {
        // Um aviso aberto volta para hoje, mesmo que outro dia estivesse na tela.
        case .today: TodayView().id(reminders.openings)
        case .menu: MenuView { isImporting = true }
        case .vitamins: VitaminsView()
        }
    }
}

extension AppModel.Notice {
    fileprivate var title: String {
        switch self {
        case .cannotSave: "Não consegui salvar"
        case .cannotOpen: "Não consegui abrir sua dieta"
        case .startedOver: "Sua dieta precisou recomeçar"
        case .recovered: "Recuperei uma cópia da sua dieta"
        }
    }

    fileprivate var message: String {
        switch self {
        case .cannotSave: "Verifique se há espaço livre no iPhone."
        case .cannotOpen: "Seus dados continuam guardados. Veja se há uma atualização do app."
        case .recovered: "O arquivo estava danificado. Confira o que você marcou desde ontem: pode faltar algo."
        case .startedOver: "O arquivo estava danificado. Guardei uma cópia dele. Importe a dieta de novo para continuar."
        }
    }
}
