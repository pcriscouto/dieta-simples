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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isChatOpen = false
    @State private var isChatFull = false
    /// A conferência aberta saiu da Conversa.
    @State private var reviewed = false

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
        // Conferida a dieta que a Conversa fez, a Conversa volta, para seguir de onde parou.
        .fullScreenCover(item: $importing, onDismiss: { if reviewed { reviewed = false; openChat() } }) { importing in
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
        .onChange(of: reminders.openings) { tab = .today; closeChat() }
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

    /// A Conversa não é uma aba: o pedido do dock cresce até virar ela, por cima da tela em que a pessoa está.
    private func openChat(_ opening: Conversation.Opening? = nil) {
        if let opening { conversation.opening = opening }
        let isFull = !conversation.isEmpty || opening == .write
        withAnimation(Docking.opening(reduceMotion)) {
            isChatFull = isFull
            isChatOpen = true
        }
    }

    private func closeChat() {
        withAnimation(Docking.closing(reduceMotion)) { isChatOpen = false }
    }

    /// As duas telas ficam vivas, uma sobre a outra: trocar de aba não perde a rolagem nem o que estava aberto,
    /// e a tela nova chega deslizando um pouco do lado da aba, em vez de um corte seco.
    /// O dock é um só, por cima das duas: a aba escolhida desliza dentro dele, e dele cresce a Conversa.
    private var screens: some View {
        let tabs: [AppTab] = [.today, .menu]
        return ZStack {
            screen(.today, in: tabs) {
                // Um aviso aberto volta para hoje, mesmo que outro dia estivesse na tela.
                TodayView(returns: returns).id(reminders.openings).dietWork(conversation.work, onOpen: { openChat() })
                    .environment(\.askChatGPT, chatGPT.isConnected ? { text in openChat(.ask(text)) } : nil)
                    .environment(\.chooseIdeas, chatGPT.isConnected ? { openChat(.choose(request: $0, proteins: $1)) } : nil)
            }
            screen(.menu, in: tabs) {
                MenuView { importing = Importing() }.dietWork(conversation.work, onOpen: { openChat() })
            }
        }
        // Entre uma tela e outra, aparece o mesmo prado, e não um clarão.
        .background { Meadow() }
        // O espaço do dock em cada tela: o que rola passa por baixo do vidro.
        .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: Docking.height) }
        // O teclado da Conversa não empurra a tela de baixo; só a Conversa sobe com ele.
        .ignoresSafeArea(.keyboard)
        .accessibilityHidden(isChatOpen)
        .overlay {
            Dock(
                tabs: tabs, selection: selection, isOpen: isChatOpen, isFull: $isChatFull,
                isWriting: conversation.isWriting,
                onOpen: chatGPT.isConnected || isChatOpen ? { openChat($0) } : nil, onClose: closeChat
            ) {
                ChatView(conversation: conversation) { reading in
                    // A conferência ocupa a tela toda: primeiro a Conversa volta para o dock.
                    closeChat()
                    Task {
                        try? await Task.sleep(for: .milliseconds(450))
                        reviewed = true
                        importing = Importing(reading: reading)
                    }
                } onClose: { closeChat() }
            }
        }
        .onChange(of: conversation.isWriting) { _, writing in
            if writing { withAnimation(Docking.opening(reduceMotion)) { isChatFull = true } }
        }
        .onChange(of: conversation.isEmpty) { _, empty in
            if !empty { withAnimation(Docking.opening(reduceMotion)) { isChatFull = true } }
        }
    }

    private func screen(_ which: AppTab, in tabs: [AppTab], @ViewBuilder content: () -> some View) -> some View {
        let isOn = tab == which
        // Do lado de onde a aba está no dock: à esquerda as de antes, à direita as de depois.
        let side: CGFloat = (tabs.firstIndex(of: which) ?? 0) < (tabs.firstIndex(of: tab) ?? 0) ? -1 : 1
        return content()
            .opacity(isOn ? 1 : 0)
            .offset(x: isOn || reduceMotion ? 0 : side * 28)
            .scaleEffect(isOn || reduceMotion ? 1 : 0.985)
            .blur(radius: isOn || reduceMotion ? 0 : 5)
            .allowsHitTesting(isOn)
            // A tela de trás não existe para o VoiceOver: vira um elemento vazio e escondido.
            .accessibilityElement(children: isOn ? .contain : .ignore)
            .accessibilityHidden(!isOn)
            .zIndex(isOn ? 1 : 0)
            .animation(transition(isOn), value: tab)
    }

    /// A que sai some depressa; a que chega vem logo atrás, sem as duas se sobreporem.
    private func transition(_ arriving: Bool) -> Animation {
        if reduceMotion { return .easeInOut(duration: 0.2) }
        return arriving ? .smooth(duration: 0.4).delay(0.08) : .easeOut(duration: 0.16)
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

/// O fundo de Hoje e do Plano: papel creme no alto, com um sopro de sálvia embaixo.
struct Meadow: View {
    var body: some View {
        LinearGradient(colors: [.morning, .meadow], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
    }
}
