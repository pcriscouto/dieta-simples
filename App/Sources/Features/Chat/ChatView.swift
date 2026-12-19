import ChatGPT
import DietApplication
import DietDomain
import DietExchange
import SwiftUI

/// Perguntar sobre a dieta e pedir mudanças. Nada muda no cardápio sem um toque da pessoa.
struct ChatView: View {
    @Environment(AppModel.self) private var model
    @Environment(ChatGPTSession.self) private var chatGPT
    @Bindable var conversation: Conversation
    /// Conferir a dieta nova.
    let onReview: (DietReading) -> Void
    /// A Conversa volta para o dock.
    let onClose: () -> Void
    @State private var isShowingAccount = false
    @State private var position = ScrollPosition()
    /// Acompanha a resposta que chega, até a pessoa subir para ler o que veio antes.
    @State private var isFollowing = true
    @State private var signInProblem: ChatGPTProblem?
    /// O espaço livre entre o título e o campo.
    @State private var stage: CGFloat = 0
    /// De onde a fala levanta voo.
    @State private var composer = CGRect.zero
    /// Quanto a conversa foi puxada para baixo, além do começo.
    @State private var pull: CGFloat = 0
    /// Passou do limite: ao soltar, a conversa recomeça.
    @State private var isArmed = false
    /// As falas descendo antes de sumir.
    @State private var isLeaving = false
    /// O dedo está na conversa: só ele arma o recomeço, não a volta da rolagem.
    @State private var isPulling = false
    @Namespace private var link
    @FocusState private var isWriting: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var composing: Bool {
        conversation.dictation.active || !conversation.draft.isEmpty || conversation.attachment != nil
    }

    private var motion: Animation? { reduceMotion ? nil : .flow }

    /// Uma cena só, do título ao campo: o conteúdo passa por baixo dos dois, sem corte.
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if conversation.isEmpty {
                    start.frame(maxWidth: .infinity, minHeight: composing ? stage : 0)
                        .transition(Mist(rise: 0, scale: 1))
                } else {
                    talk
                }
                if let problem = conversation.problem {
                    ProblemCard(problem: problem) { conversation.ask(chatGPT, model) }.transition(.mist)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .offset(y: isLeaving ? 80 : 0)
            .opacity(isLeaving ? 0 : 1)
            // No espaço que o puxão abre acima das falas.
            .overlay(alignment: .top) { if canRestart { PullPencil(pull: pull, threshold: Self.threshold).offset(y: -pull / 2 - 22) } }
        }
        .scrollDisabled(conversation.dictation.active)
        .allowsHitTesting(!conversation.dictation.active)
        .scrollPosition($position)
        .defaultScrollAnchor(.top, for: .alignment)
        .defaultScrollAnchor(!conversation.isEmpty && isFollowing ? .bottom : .top, for: .sizeChanges)
        .onScrollGeometryChange(for: CGFloat.self) { area in
            // Estas medidas já vêm sem o título e o campo.
            (area.bounds.height - 16).rounded()
        } action: { _, height in
            withAnimation(motion) { stage = max(height, 0) }
        }
        .onScrollGeometryChange(for: CGFloat.self) { area in
            max(-(area.contentOffset.y + area.contentInsets.top), 0)
        } action: { _, beyond in
            pull = beyond
        }
        .onChange(of: pull) { _, pull in
            let armed = isPulling && pull >= Self.threshold && canRestart
            if isArmed != armed { isArmed = armed }
        }
        .sensoryFeedback(trigger: isArmed) { _, isArmed in isArmed ? .impact(weight: .medium) : nil }
        .onScrollPhaseChange { old, phase, context in
            isPulling = phase == .interacting
            if old == .interacting, phase != .interacting, isArmed, canRestart { restart() } else if !isPulling { isArmed = false }
            let area = context.geometry
            switch phase {
            case .interacting: isFollowing = false
            case .idle:
                isFollowing = isFollowing || area.bounds.maxY + area.contentInsets.top >= area.contentSize.height - 60
            default: break
            }
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .task(id: conversation.opening) { open() }
        .task(id: conversation.messages.count) {
            // Só depois de a fala nova ocupar o lugar dela: antes, o fim ainda é o antigo.
            if conversation.isEmpty {
                isFollowing = true
                position.scrollTo(edge: .top)
                return
            }
            if conversation.messages.last?.role == .user { isFollowing = true }
            guard isFollowing, (try? await Task.sleep(for: .milliseconds(400))) != nil else { return }
            withAnimation(motion) { position.scrollTo(edge: .bottom) }
        }
        .onChange(of: conversation.arriving) { if isFollowing { position.scrollTo(edge: .bottom) } }
        .onChange(of: conversation.building) { if isFollowing { position.scrollTo(edge: .bottom) } }
        .onAppear { if !conversation.isEmpty { position.scrollTo(edge: .bottom) } }
        // Nada é cortado numa linha: o que rola se desfaz antes do título e atrás do campo.
        .scrollEdgeEffectHidden(true, for: .all)
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 22)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 28)
            }
            .padding(.top, -14).padding(.bottom, -26)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            header.disabled(conversation.dictation.active).padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 8)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 0) { footer }.padding(.horizontal, 16).padding(.top, 8)
        }
        .background {
            ZStack {
                Color.ground
                if chatGPT.isConnected {
                    LinearGradient(colors: [.yellow.opacity(0.14), .green.opacity(0.16), .clear],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                        .mask(LinearGradient(colors: [.white, .white, .clear], startPoint: .top, endPoint: .bottom))
                        .opacity(conversation.isEmpty ? 1 : 0.4)
                }
            }
            .ignoresSafeArea()
        }
        .animation(motion, value: conversation.dictation.active)
        .animation(motion, value: conversation.isEmpty && composing)
        .animation(motion, value: isWriting)
        .onChange(of: isWriting) { _, isWriting in conversation.isWriting = isWriting }
        .onDisappear { conversation.isWriting = false }
        .sheet(isPresented: $isShowingAccount) { ChatGPTSheet() }
    }

    /// Quanto puxar para recomeçar.
    private static let threshold: CGFloat = 72

    /// Puxar só recomeça o que o botão de lápis recomeçaria.
    private var canRestart: Bool { !conversation.isEmpty && !conversation.dictation.active }

    /// Puxar além do limite e soltar é o mesmo que o lápis: as falas descem, somem e a conversa fica vazia.
    private func restart() {
        isArmed = false
        guard !reduceMotion else { conversation.clear(); return }
        withAnimation(.easeIn(duration: 0.24)) { isLeaving = true } completion: {
            conversation.clear()
            isLeaving = false
        }
    }

    private var header: some View {
        ScreenHeader(title: "Conversa") {
            // Numa conversa vazia, já é a nova.
            if !conversation.isEmpty {
                Button { withAnimation(motion) { conversation.clear() } } label: { circle("square.and.pencil") }
                    .accessibilityLabel("Nova conversa")
                    .transition(.opacity)
            }
            Menu {
                if chatGPT.isConnected { Button("Conta do ChatGPT", systemImage: "person.crop.circle") { isShowingAccount = true } }
            } label: {
                circle("ellipsis")
            }
            .accessibilityLabel("Mais opções")
            Button(action: onClose) { circle("xmark") }
                .accessibilityLabel("Fechar a Conversa")
        }
    }

    private func circle(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.headline).foregroundStyle(.ink)
            .frame(width: 44, height: 44).background(.white, in: .circle)
    }

    // MARK: Começo

    @ViewBuilder private var start: some View {
        if chatGPT.isConnected {
            ChatStart(variation: conversation.openingVariation, hasDraft: composing, editing: isWriting && composing,
                      listener: conversation.dictation.listener, link: link, write: write, send: send)
        } else {
            Text("Pergunte ou peça uma mudança.").foregroundStyle(.muted).padding(.horizontal, 4)
        }
    }

    /// Deixa a frase começada, para a pessoa terminar.
    private func write(_ text: String) {
        conversation.draft = text
        isWriting = true
    }

    // MARK: Falas

    @ViewBuilder private var talk: some View {
        ForEach(conversation.messages) { message in
            if message.role == .user {
                let isNew = conversation.isAnswering && message.id == conversation.messages.last?.id
                UserBubble(message: message, from: isNew && !reduceMotion ? composer : nil)
                    .transition(AsymmetricTransition(insertion: .identity, removal: Mist(rise: 0)))
            } else {
                answer(message).transition(.mist)
            }
        }
        if let text = conversation.arriving {
            if !text.isEmpty { AnswerText(text: text, from: 0, isArriving: true).transition(.identity) }
            if let building = conversation.building {
                BuildingCard(progress: building).transition(.mist)
            } else {
                LivingDot(size: 40, link: link)
                    .zIndex(-1)
                    .padding(.horizontal, 4).padding(.vertical, 6)
                    .transition(.scale(scale: 0.3, anchor: .leading).combined(with: .opacity))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(text.isEmpty ? "Pensando" : "Escrevendo")
            }
        }
    }

    @ViewBuilder private func answer(_ message: Conversation.Message) -> some View {
        if let answer = message.answer {
            if !answer.text.isEmpty { AnswerText(text: answer.text, from: message.arrived).transition(.identity) }
            if let name = answer.week, let week = MealWeek(name, in: model.recent, of: model.diary), week.settledCount > 0 { MealWeekCard(week: week) }
            pictures(answer, message)
            if !answer.ate.isEmpty, let day = message.day { eatenCard(answer, message, day) }
            if answer.options.first?.places.count == 1 {
                DishGallery(ideas: answer.options, estimated: answer.estimated)
            } else if !answer.options.isEmpty {
                optionsCard(answer, message)
            }
            if !answer.changes.isEmpty { changeCard(answer, message) }
            if let request = answer.adjust, let diet = model.diet { workCard(request, message, diet) }
            if answer.isBroken {
                Text("Esta ideia veio incompleta e não dá para usar. Peça de novo.").font(.subheadline).foregroundStyle(.muted).padding(.horizontal, 4)
            }
            if message.id == conversation.messages.last?.id, !conversation.isAnswering { chips(answer, message) }
        }
    }

    /// Os cartões que só mostram: os números saem do registro e mudam com ele.
    @ViewBuilder private func pictures(_ answer: ChatAnswer, _ message: Conversation.Message) -> some View {
        if let view = answer.day, view.day.key <= model.today.key {
            let record = model.diary.record(of: view.day)
            DayCard(record: record, today: model.today, yesterday: model.recent.dropLast().last, measure: view.measure)
        }
        if let trend = answer.trend {
            let records = message.trendDays.map(model.diary.record)
            if records.contains(where: { !$0.isEmpty }) { TrendCard(records: records, today: model.today, measure: trend.measure) }
        }
        if let menu = answer.menu, let plan = model.diet?.plan(menu.plan) {
            MenuCard(plan: plan, meal: plan.meals.first { $0.id == menu.meal })
        }
    }

    private func eatenCard(_ answer: ChatAnswer, _ message: Conversation.Message, _ day: CalendarDay) -> some View {
        EatenCard(ideas: answer.ate, estimated: answer.estimated) { idea in
            let state = model.todayState(on: day, now: model.currentMinutes, opened: nil, adding: idea.minutes)
            let meal = state.overview?.meals.first { $0.id == idea.meal }
            let status = model.diary.status(of: idea, on: day)
            let registered = status == .registered ? meal?.minutes ?? state.overview?.extras.first { $0.id == idea.id }?.minutes : nil
            return EatenCard.Place(
                status: status, moment: meal?.meal.name ?? state.adding?.moment ?? "", minutes: registered ?? idea.minutes,
                latest: model.time(on: day) ?? 24 * 60 - 1)
        } onTime: { idea, minutes in
            var idea = idea
            idea.minutes = minutes
            conversation.change(message.id, idea)
        } onEat: { idea in
            withAnimation { model.edit("comeu, pela Conversa", dayKey: day.key) { $0.register(idea, on: $1) } }
        } onUndo: { idea in
            withAnimation { model.edit("desfez o que comeu, pela Conversa", dayKey: day.key) { $0.unregister(idea, on: $1) } }
        }
    }

    private func optionsCard(_ answer: ChatAnswer, _ message: Conversation.Message) -> some View {
        OptionsCard(ideas: answer.options, estimated: answer.estimated, plans: model.diet?.plans ?? []) { idea in
            if !model.diary.hasPlaces(of: idea) { return .outdated }
            guard model.diary.has(idea) else { return .open }
            return message.added.contains(idea.dish.slug) ? .added : .known
        } onAdd: { idea in
            withAnimation {
                model.edit("somou um prato às opções pela Conversa") { $0.add(idea, today: $1) }
                conversation.markAdded(message.id, idea.dish, true)
            }
        } onUndo: { idea in
            withAnimation {
                model.edit("tirou das opções um prato da Conversa") { $0.remove(idea, today: $1) }
                conversation.markAdded(message.id, idea.dish, false)
            }
        }
    }

    private func changeCard(_ answer: ChatAnswer, _ message: Conversation.Message) -> some View {
        let state: ChangeCard.State =
            if let accepted = message.accepted {
                .accepted(onlyToday: accepted.isOnlyToday, canUndo: model.diary.canUndo(accepted.edit, today: model.today))
            } else if model.diary.canApply(answer.changes) { .open } else { .outdated }
        return ChangeCard(changes: answer.changes, estimated: answer.estimated, plans: model.diet?.plans ?? [], state: state) {
            withAnimation { conversation.use(message.id, model) }
        } onUndo: {
            guard let edit = message.accepted?.edit else { return }
            model.edit("desfez uma ideia da Conversa") { $0.undo(edit, today: $1) }
            withAnimation { conversation.accept(message.id, nil) }
        }
    }

    private func workCard(_ request: String, _ message: Conversation.Message, _ diet: Diet) -> some View {
        let isOwner = conversation.workOwner == message.id
        return DietWorkCard(request: request, diet: diet, work: isOwner ? conversation.work : nil, isBusy: !isOwner && conversation.work.isRunning) {
            withAnimation { conversation.startWork(request, for: message.id, diet, chatGPT) }
        } onResume: {
            conversation.work.resume(with: chatGPT)
        } onCancel: {
            withAnimation { conversation.cancelWork() }
        } onOpen: {
            if let reading = conversation.work.reading { onReview(reading) }
        }
    }

    @ViewBuilder private func chips(_ answer: ChatAnswer, _ message: Conversation.Message) -> some View {
        let once = answer.changes.count == 1 && message.accepted == nil
            ? answer.changes.first.flatMap { model.diary.canServeOnce($0, today: model.today) ? $0 : nil } : nil
        let replies = answer.replies
        if once != nil || !replies.isEmpty {
            FlowLayout {
                ForEach(replies, id: \.self) { reply in chip(reply) { send(reply) } }
                if let once {
                    chip("Trocar só hoje") {
                        var edit: MenuEdit?
                        model.edit("trocou o prato de hoje pela Conversa") { edit = $0.serveOnce(once, today: $1) }
                        withAnimation { conversation.accept(message.id, edit, onlyToday: true) }
                    }
                }
            }
        }
    }

    private func chip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(title, action: action)
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.pill(.white, height: 44, fullWidth: false))
    }

    // MARK: Escrever

    /// Vindo da barra "Peça ou conte": já com o teclado ou já ouvindo. Ouvir só com o campo vazio, para não juntar ao que estava escrito.
    private func open() {
        guard let opening = conversation.opening, chatGPT.isConnected else { return }
        conversation.opening = nil
        switch opening {
        // Abre mostrando os caminhos, sem o teclado por cima: o campo espera o toque.
        case .write: break
        case .ask(let text):
            guard !conversation.isAnswering else { return }
            send(text)
        case .choose(let request, let proteins):
            withAnimation(motion) { conversation.choose(request, proteins: proteins) }
        case .talk:
            guard conversation.draft.isEmpty, !conversation.isAnswering, !conversation.dictation.active else { isWriting = true; return }
            conversation.dictation.begin($conversation.draft, selection: nil)
        }
    }

    @ViewBuilder private var footer: some View {
        if chatGPT.isConnected {
            ChatComposer(
                text: $conversation.draft, attachment: $conversation.attachment, prompt: "Pergunte ou peça",
                isAnswering: conversation.isAnswering, isWriting: $isWriting, onSend: { send(conversation.draft) },
                onStop: { withAnimation(motion) { conversation.stop() } }, dictation: conversation.dictation)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { composer = $0 }
                // Para o dock saber onde pousar a Conversa ao encolher: o campo dela sobre o pedido.
                .background { GeometryReader { Color.clear.preference(key: ComposerMid.self, value: $0.frame(in: .named(ComposerMid.space)).midY) } }
            if !isWriting {
                UsageLine { isShowingAccount = true }.disabled(conversation.dictation.active).transition(.opacity)
            }
        } else {
            VStack(spacing: 8) {
                if let signInProblem { ProblemCard(problem: signInProblem) }
                ChatGPTButton { failure in signInProblem = failure.map { failure in ChatGPTProblem(failure) } }.display(.title3)
            }
            .padding(.bottom, 8)
        }
    }

    private func send(_ text: String) {
        isWriting = false
        withAnimation(motion) { conversation.send(text, chatGPT, model) }
    }
}

private struct UserBubble: View {
    let message: Conversation.Message
    /// O campo de onde ela acabou de sair. `nil` se já estava na conversa.
    let from: CGRect?
    @State private var landed: Bool

    init(message: Conversation.Message, from: CGRect?) {
        (self.message, self.from) = (message, from)
        _landed = State(initialValue: from == nil)
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            if let attachment = message.attachment {
                if let image = attachment.image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(width: 160, height: 160).clipShape(.rect(cornerRadius: 22))
                        .accessibilityLabel(attachment.title)
                } else {
                    Label(attachment.title, systemImage: "doc.text").font(.subheadline).lineLimit(2).modifier(Bubble())
                }
            }
            if !message.raw.isEmpty { Text(message.raw).modifier(Bubble(isFormed: landed)) }
        }
        // O texto parte de onde estava escrito; o balão se forma no caminho.
        .visualEffect { [from, landed] content, place in
            let home = place.frame(in: .global)
            let start = from.map { CGSize(width: $0.minX + 35 - home.minX, height: $0.minY + 5 - home.minY) } ?? .zero
            return content.offset(landed ? .zero : start)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.leading, 60)
        .onAppear { withAnimation(.flow) { landed = true } }
    }
}

/// O que a pessoa disse, à direita.
struct Bubble: ViewModifier {
    var isFormed = true

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(
                Color.soft.opacity(isFormed ? 1 : 0),
                in: UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 22, bottomTrailingRadius: 6, topTrailingRadius: 22))
    }
}

private struct AnswerText: View {
    let text: String
    /// As letras que já estavam na tela. `nil` mostra tudo de uma vez.
    let from: Int?
    var isArriving = false
    @State private var settled = false

    var body: some View {
        Group {
            if let from, isArriving || !settled {
                ArrivingText(Text(styled), count: text.unicodeScalars.count, from: from)
                    .task {
                        guard !isArriving, (try? await Task.sleep(for: .seconds(1))) != nil else { return }
                        settled = true
                    }
            } else {
                // A seleção só entra com o texto pronto: ela e o surgir das letras não convivem.
                Text(styled).textSelection(.enabled)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 4)
    }

    /// Só negrito e itálico: um link numa resposta poderia levar a qualquer lugar.
    private var styled: AttributedString {
        guard var styled = try? AttributedString(
            markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
        else { return AttributedString(text) }
        styled.link = nil
        return styled
    }
}

/// O lápis que aparece ao puxar a conversa: cresce com o arrasto, o anel fecha no limite e ele dá um estalo.
private struct PullPencil: View {
    let pull: CGFloat
    let threshold: CGFloat

    var body: some View {
        let progress = min(pull / threshold, 1)
        let isArmed = pull >= threshold
        ZStack {
            Circle().stroke(Color.line, lineWidth: 2.5)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(Color.leaf, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: "square.and.pencil")
                .font(.headline)
                .foregroundStyle(isArmed ? Color.leaf : .ink)
        }
        .frame(width: 40, height: 40)
        .background(Circle().fill(.white.opacity(isArmed ? 1 : 0.7)))
        .scaleEffect(0.4 + 0.6 * progress)
        .scaleEffect(isArmed ? 1.12 : 1)
        .opacity(Double(min(pull / 30, 1)))
        .animation(.spring(duration: 0.3, bounce: 0.6), value: isArmed)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
