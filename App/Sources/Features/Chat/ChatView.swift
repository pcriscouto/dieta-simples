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
    @State private var isShowingAccount = false
    @State private var position = ScrollPosition()
    /// Acompanha a resposta que chega, até a pessoa subir para ler o que veio antes.
    @State private var isFollowing = true
    @State private var signInProblem: ChatGPTProblem?
    @FocusState private var isWriting: Bool

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if conversation.isEmpty { start } else { talk }
                    if let problem = conversation.problem {
                        ProblemCard(problem: problem) { conversation.ask(chatGPT, model) }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .scrollPosition($position)
            .defaultScrollAnchor(isFollowing ? .bottom : .top, for: .sizeChanges)
            .onScrollPhaseChange { _, phase, context in
                let area = context.geometry
                switch phase {
                case .interacting: isFollowing = false
                case .idle: isFollowing = isFollowing || area.visibleRect.maxY >= area.contentSize.height - 60
                default: break
                }
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .task(id: conversation.messages.count) {
                // Só depois de a fala nova ocupar o lugar dela: antes, o fim ainda é o antigo.
                if conversation.messages.last?.role == .user { isFollowing = true }
                guard isFollowing, !conversation.isEmpty, (try? await Task.sleep(for: .milliseconds(400))) != nil else { return }
                withAnimation { position.scrollTo(edge: .bottom) }
            }
            .onChange(of: conversation.arriving) { if isFollowing { position.scrollTo(edge: .bottom) } }
            .onChange(of: conversation.building) { if isFollowing { position.scrollTo(edge: .bottom) } }
            .onAppear { if !conversation.isEmpty { position.scrollTo(edge: .bottom) } }
            footer.padding(.horizontal, 16).padding(.top, 8)
        }
        .background(Color.ground)
        .onChange(of: isWriting) { _, isWriting in conversation.isWriting = isWriting }
        .onDisappear { (conversation.isWriting, conversation.isTalking) = (false, false) }
        .sheet(isPresented: $isShowingAccount) { ChatGPTSheet() }
    }

    private var header: some View {
        ScreenHeader(title: "Conversa") {
            // Numa conversa vazia, já é a nova.
            if !conversation.isEmpty {
                Button { withAnimation(.snappy) { conversation.clear() } } label: { circle("square.and.pencil") }
                    .accessibilityLabel("Nova conversa")
                    .transition(.opacity)
            }
            Menu {
                if chatGPT.isConnected { Button("Conta do ChatGPT", systemImage: "person.crop.circle") { isShowingAccount = true } }
            } label: {
                circle("ellipsis")
            }
            .accessibilityLabel("Mais opções")
        }
    }

    private func circle(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.headline).foregroundStyle(.ink)
            .frame(width: 44, height: 44).background(.white, in: .circle)
    }

    // MARK: Começo

    @ViewBuilder private var start: some View {
        Text("Pergunte ou peça uma mudança.")
            .foregroundStyle(.muted)
            .padding(.horizontal, 4)
        if chatGPT.isConnected {
            VStack(spacing: 8) {
                ChoiceRow(title: "Contar o que comi", detail: "Entra no dia, na hora certa", symbol: "plus") {
                    write("Comi ")
                }
                if ChatSharing.saved.log {
                    ChoiceRow(title: "Como foi meu dia ontem?", detail: "Refeições, nutrientes e metas", symbol: "chart.bar.fill") {
                        send("Como foi meu dia ontem?")
                    }
                }
                ChoiceRow(title: "Como foi minha semana?", detail: "O que seguiu o plano e o que fugiu", symbol: "calendar") {
                    send("Como foi minha semana?")
                }
                ChoiceRow(title: "Ter mais opções", detail: "Pratos novos para uma refeição", symbol: "plus.circle") {
                    write("Quero mais opções de ")
                }
                ChoiceRow(title: "Trocar um prato", detail: "Por gosto, preço ou tempo", symbol: "arrow.up.arrow.down") {
                    write("Quero trocar ")
                }
                ChoiceRow(title: "Usar o que tem em casa", detail: "Você diz os alimentos, ele monta", symbol: "fork.knife") {
                    write("Tenho em casa: ")
                }
                ChoiceRow(title: "Mudar os horários", detail: "Quando a rotina ou o treino muda", symbol: "clock") {
                    write("Quero mudar o horário ")
                }
            }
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
            if message.role == .user { UserBubble(message: message) } else { answer(message) }
        }
        if let text = conversation.arriving {
            if !text.isEmpty { AnswerText(text: text) }
            if let building = conversation.building {
                BuildingCard(progress: building)
            } else {
                // Grande enquanto pensa; encolhe e acompanha o texto quando a resposta começa.
                LivingDot(size: text.isEmpty ? 72 : 30)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 6)
                    .animation(.spring(duration: 0.6, bounce: 0.3), value: text.isEmpty)
                    .transition(.scale(scale: 0.3, anchor: .leading).combined(with: .opacity))
                    .accessibilityElement()
                    .accessibilityLabel(text.isEmpty ? "Pensando" : "Escrevendo")
            }
        }
    }

    @ViewBuilder private func answer(_ message: Conversation.Message) -> some View {
        if let answer = message.answer {
            if !answer.text.isEmpty { AnswerText(text: answer.text) }
            if let name = answer.week, let week = MealWeek(name, in: model.recent, of: model.diary), week.settledCount > 0 { MealWeekCard(week: week) }
            pictures(answer, message)
            if !answer.ate.isEmpty, let day = message.day { eatenCard(answer, message, day) }
            if !answer.options.isEmpty { optionsCard(answer, message) }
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
                .accepted(onlyToday: accepted.isOnlyToday, canUndo: model.diary.canUndo(accepted.edit))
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
        // Falando, as respostas prontas ficam junto do microfone.
        let replies = conversation.isTalking ? [] : answer.replies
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

    @ViewBuilder private var footer: some View {
        if chatGPT.isConnected, conversation.isTalking {
            VoiceTalk(conversation: conversation) { withAnimation(.snappy) { conversation.isTalking = false } }
                .padding(.bottom, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        } else if chatGPT.isConnected {
            ChatComposer(
                text: $conversation.draft, attachment: $conversation.attachment, prompt: "Pergunte ou peça",
                isAnswering: conversation.isAnswering, isWriting: $isWriting, onSend: { send(conversation.draft) },
                onStop: conversation.stop,
                onTalk: {
                    isWriting = false
                    withAnimation(.snappy) { conversation.isTalking = true }
                })
            if !isWriting { UsageLine { isShowingAccount = true } }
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
        withAnimation { conversation.send(text, isSpoken: conversation.isTalking, chatGPT, model) }
    }
}

private struct UserBubble: View {
    let message: Conversation.Message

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
            if !message.raw.isEmpty { Text(message.raw).modifier(Bubble()) }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.leading, 60)
    }
}

/// O que a pessoa disse, à direita.
struct Bubble: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(
                .soft, in: UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 22, bottomTrailingRadius: 6, topTrailingRadius: 22))
    }
}

private struct AnswerText: View {
    let text: String

    var body: some View {
        Text(styled).textSelection(.enabled).padding(.horizontal, 4)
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
