import ChatGPT
import DietApplication
import DietExchange
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(ReminderCenter.self) private var reminders
    @State private var tab = AppTab.today
    @State private var returns = 0
    @Environment(ChatGPTSession.self) private var chatGPT
    /// Aqui para continuar respondendo com outra aba aberta. Some quando o app fecha.
    @State private var conversation = Conversation()
    @State private var importing: Importing?

    /// Trazer uma dieta, ou conferir a que a Conversa fez.
    private struct Importing: Identifiable {
        let id = UUID()
        var reading: DietReading?
        var start = WelcomeView.Start.mine
    }

    var body: some View {
        @Bindable var model = model
        Group {
            if model.diet == nil {
                WelcomeView { importing = Importing(start: $0) }
            } else {
                screens
            }
        }
        .background(Color.ground)
        .tint(.leaf)
        .foregroundStyle(.ink)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .fullScreenCover(item: $importing) { importing in
            ImportView(reading: importing.reading, creating: importing.start == .create, otherAI: importing.start == .otherAI) {
                if importing.reading == nil { tab = .today } else { conversation.work.markUsed(model.diet) }
            }
        }
        // Saiu da conta ou entrou com outra: a conversa era dela.
        .onChange(of: chatGPT.email) { old, _ in if old != nil { conversation.clear() } }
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

    /// Tocar em "Hoje" com ela aberta volta para hoje, como em qualquer app do iOS.
    private var selection: Binding<AppTab> {
        Binding { tab } set: { new in
            if new == .today, tab == .today { returns += 1 }
            tab = new
        }
    }

    private func openChat() { tab = .chat }

    /// As abas do iOS, com a barra delas escondida: no lugar, o dock, com as abas e o pedido na mesma linha.
    private var screens: some View {
        let isChatOn = chatGPT.isConnected || tab == .chat
        return TabView(selection: selection) {
            Tab(value: AppTab.today) {
                // Um aviso aberto volta para hoje, mesmo que outro dia estivesse na tela.
                TodayView(returns: returns).id(reminders.openings).dietWork(conversation.work, onOpen: openChat).background { Meadow() }
                    .environment(\.askChatGPT, chatGPT.isConnected ? { text in conversation.opening = .ask(text); tab = .chat } : nil)
                    .safeAreaBar(edge: .bottom) { dock(isChatOn) }
                    .toolbarVisibility(.hidden, for: .tabBar)
            } label: { AppTab.today.label }
            Tab(value: AppTab.menu) {
                MenuView { importing = Importing() }.dietWork(conversation.work, onOpen: openChat).background { Meadow() }
                    .safeAreaBar(edge: .bottom) { dock(isChatOn) }
                    .toolbarVisibility(.hidden, for: .tabBar)
            } label: { AppTab.menu.label }
            // Se a sessão termina no meio da conversa, a aba fica para a pessoa entrar de novo.
            if isChatOn {
                Tab(value: AppTab.chat) {
                    ChatView(conversation: conversation) { importing = Importing(reading: $0) }
                        .safeAreaBar(edge: .bottom) { dock(isChatOn) }
                        .toolbarVisibility(.hidden, for: .tabBar)
                } label: { AppTab.chat.label }
            }
        }
    }

    @ViewBuilder private func dock(_ isChatOn: Bool) -> some View {
        // Escrevendo na Conversa, o teclado fica com o campo dela.
        if !(tab == .chat && conversation.isWriting) {
            Dock(
                tabs: isChatOn ? [.today, .menu, .chat] : [.today, .menu], selection: selection,
                onOpen: chatGPT.isConnected && tab != .chat ? { opening in
                    conversation.opening = opening
                    tab = .chat
                } : nil
            )
            .transition(.move(edge: .bottom).combined(with: .opacity))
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

/// O fundo de Hoje e do Plano: creme no alto, verde bem claro embaixo.
/// O alto da tela, na cor do fundo: o que rola some por baixo do relógio em vez de passar por cima dele.
struct TopFade: View {
    var body: some View {
        GeometryReader { proxy in
            let top = proxy.safeAreaInsets.top
            LinearGradient(
                stops: [.init(color: .morning, location: 0), .init(color: .morning, location: 0.62), .init(color: .morning.opacity(0), location: 1)],
                startPoint: .top, endPoint: .bottom)
                .frame(height: top + 24)
                .offset(y: -top)
        }
        .frame(height: 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct Meadow: View {
    var body: some View {
        LinearGradient(colors: [.morning, .meadow], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
    }
}
