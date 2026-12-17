import ChatGPT
import DietApplication
import DietDomain
import DietExchange
import SwiftUI

/// A conversa com o ChatGPT. Fica só na memória: nem o app nem a OpenAI guardam.
@Observable
final class Conversation {
    struct Attachment {
        let title: String
        let image: UIImage?
        let input: ChatGPTInput
    }

    struct Message: Identifiable {
        let id = UUID()
        let role: ChatGPTMessage.Role
        /// Como foi ou veio, com o trecho que é só para o app: vai junto na próxima pergunta.
        let raw: String
        /// Foi falada, e a transcrição pode ter errado.
        var isSpoken = false
        var attachment: Attachment?
        var answer: ChatAnswer?
        /// O dia da resposta: o que a pessoa contou que comeu entra nele, mesmo depois da meia-noite.
        var day: CalendarDay?
        /// Datas do gráfico na hora da pergunta. Os valores continuam vindo do diário.
        var trendDays: [CalendarDay] = []
        /// A mudança aceita, para dar para desfazer.
        var accepted: Accepted?
        /// Os pratos desta resposta que a pessoa somou às opções, pelo nome.
        var added: Set<String> = []
    }

    struct Accepted {
        let edit: MenuEdit
        let isOnlyToday: Bool
    }

    private(set) var messages: [Message] = []
    /// A resposta que está chegando. `nil` quando não há nenhuma.
    private(set) var arriving: String?
    /// O cartão da resposta que está chegando.
    private(set) var building: ChatProgress?
    private(set) var problem: ChatGPTProblem?
    /// A dieta nova pedida por uma destas respostas.
    let work = DietWork()
    private(set) var workOwner: Message.ID?
    var draft = ""
    var attachment: Attachment?
    /// O teclado está aberto.
    var isWriting = false
    /// A conversa por voz está aberta.
    var isTalking = false
    @ObservationIgnored private var task: Task<Void, Never>?

    /// Quantas falas anteriores vão junto.
    private static let memory = 16

    var isAnswering: Bool { arriving != nil }
    var isEmpty: Bool { messages.isEmpty }

    func clear() {
        task?.cancel()
        work.cancel()
        isTalking = false
        (messages, arriving, building, problem, draft, attachment, workOwner) = ([], nil, nil, nil, "", nil, nil)
    }

    func send(_ text: String, isSpoken: Bool = false, _ chatGPT: ChatGPTSession, _ model: AppModel) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !isAnswering, !text.isEmpty || attachment != nil else { return }
        messages.append(Message(role: .user, raw: text, isSpoken: isSpoken, attachment: attachment))
        if !isSpoken { draft = "" }
        attachment = nil
        ask(chatGPT, model)
    }

    /// Repete a última pergunta, que ficou sem resposta.
    func ask(_ chatGPT: ChatGPTSession, _ model: AppModel) {
        guard !isAnswering, messages.last?.role == .user else { return }
        (arriving, building, problem) = ("", nil, nil)
        task = Task { await LongWork.run { await answer(chatGPT, model) } }
    }

    /// Fica o que já chegou. Se não chegou nada, a pergunta volta para o campo.
    func stop() {
        task?.cancel()
        let text = arriving ?? ""
        (arriving, building) = (nil, nil)
        if !text.isEmpty {
            messages.append(Message(role: .assistant, raw: text, answer: ChatAnswer(text, diet: nil, own: [])))
        } else if let last = messages.popLast() {
            if draft.isEmpty { draft = last.raw }
            attachment = attachment ?? last.attachment
        }
    }

    // MARK: A dieta nova

    func startWork(_ request: String, for id: Message.ID, _ diet: Diet, _ chatGPT: ChatGPTSession) {
        workOwner = id
        work.start(.correction(request, of: diet), with: chatGPT)
    }

    func cancelWork() {
        work.cancel()
        workOwner = nil
    }

    // MARK: Aceitar

    /// Usa no cardápio a mudança proposta.
    func use(_ id: Message.ID, _ model: AppModel) {
        guard let changes = messages.first(where: { $0.id == id })?.answer?.changes else { return }
        var edit: MenuEdit?
        model.edit("aceitou uma ideia da Conversa") { edit = $0.apply(changes, today: $1) }
        accept(id, edit)
    }

    /// O que a última resposta propôs comer e ainda espera um sim.
    func openIdeas(_ model: AppModel) -> [EatenIdea] {
        guard let last = messages.last, let day = last.day else { return [] }
        return last.answer?.ate.filter { model.diary.status(of: $0, on: day) == .open } ?? []
    }

    enum Understood {
        /// Já está em Hoje ou no cardápio.
        case done
        /// Mudou o cartão, que espera um sim.
        case changed
    }

    /// Resolve aqui mesmo uma resposta curta à última proposta: "pode", "três ovos", "foi às 8h". `nil` quando é conversa para o ChatGPT.
    func understand(_ text: String, _ model: AppModel) -> Understood? {
        guard let last = messages.last, last.role == .assistant, !isAnswering else { return nil }
        let reply = VoiceReply(text)
        let open = openIdeas(model)
        guard !open.isEmpty, let day = last.day else {
            guard reply == .yes, last.accepted == nil, let changes = last.answer?.changes, model.diary.canApply(changes) else { return nil }
            use(last.id, model)
            return .done
        }
        switch reply {
        case .yes:
            for var idea in open {
                idea.isUnsure = false
                change(last.id, idea)
                model.edit("comeu, pela voz", dayKey: day.key) { $0.register(idea, on: $1) }
            }
            return .done
        case .time(let minutes):
            guard open.count == 1, var idea = open.first, minutes <= model.time(on: day) ?? 24 * 60 - 1 else { return nil }
            idea.minutes = minutes
            change(last.id, idea)
            return .changed
        case nil:
            let corrected = open.compactMap { $0.corrected(by: text) }
            guard corrected.count == 1, let idea = corrected.first else { return nil }
            change(last.id, idea)
            return .changed
        }
    }

    func accept(_ id: Message.ID, _ edit: MenuEdit?, onlyToday: Bool = false) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[index].accepted = edit.map { Accepted(edit: $0, isOnlyToday: onlyToday) }
    }

    /// Outra hora para o que ela contou que comeu.
    func change(_ id: Message.ID, _ idea: EatenIdea) {
        guard let index = messages.firstIndex(where: { $0.id == id }),
            let place = messages[index].answer?.ate.firstIndex(where: { $0.id == idea.id })
        else { return }
        messages[index].answer?.ate[place] = idea
    }

    func markAdded(_ id: Message.ID, _ dish: MealOption, _ isAdded: Bool) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        if isAdded { messages[index].added.insert(dish.slug) } else { messages[index].added.remove(dish.slug) }
    }

    private func answer(_ chatGPT: ChatGPTSession, _ model: AppModel) async {
        let sharing = ChatSharing.saved
        let own = FoodCatalog.foods(of: model.diet, created: model.diary.createdFoods)
        model.refresh()
        let (day, minutes) = (model.today, model.minutes)
        let days = model.lastDays(30)
        if let question = messages.last, question.attachment == nil,
            let answer = ChatAnswer.localDay(question.raw, days: days, previous: messages.dropLast().last?.answer?.day, sharing: sharing),
            let view = answer.day
        {
            guard !Task.isCancelled else { return }
            let summary = "Resumo de \(view.day.key), \(view.measure?.name ?? "metas") no cartão."
            withAnimation(.smooth(duration: 0.3)) {
                (arriving, building) = (nil, nil)
                messages.append(Message(role: .assistant, raw: summary, answer: answer, day: day))
            }
            return
        }
        let instructions = ChatContext.instructions(
            model.diary, days: days, minutes: minutes, own: own, sharing: sharing)
            + (messages.last?.isSpoken == true ? VoicePrompt.talk : "")
        do {
            let text = try await chatGPT.respond(instructions: instructions, messages: history) { [weak self] text in
                guard let self, self.arriving != nil, !Task.isCancelled else { return }
                let arrived = ChatAnswer.text(of: text)
                if self.arriving != arrived { self.arriving = arrived }
                let building = ChatProgress(text, own: own)
                if self.building != building { self.building = building }
            }
            guard !Task.isCancelled else { return }
            let answer = ChatAnswer(
                text, diet: sharing.diet ? model.diet : nil, own: own, today: sharing.diet ? model.diary.overview(of: day) : nil,
                now: model.time(on: day) ?? minutes, showLog: sharing.log)
            withAnimation(.smooth(duration: 0.3)) {
                (arriving, building) = (nil, nil)
                let trendDays = answer.trend.map { Array(days.suffix($0.count)) } ?? []
                messages.append(Message(role: .assistant, raw: text, answer: answer, day: day, trendDays: trendDays))
            }
        } catch {
            guard !Task.isCancelled else { return }
            (arriving, building) = (nil, nil)
            problem = ChatGPTProblem(error)
        }
    }

    /// Só o último anexo vai de novo: cada foto ou PDF pesa no uso do plano. O nome do arquivo nunca vai: costuma trazer o da pessoa.
    private var history: [ChatGPTMessage] {
        let recent = messages.suffix(Self.memory)
        let pictured = recent.last { $0.attachment != nil }?.id
        return recent.map { message in
            var content: [ChatGPTInput] = []
            if let attachment = message.attachment {
                content.append(message.id == pictured ? attachment.input : .text(attachment.image == nil ? "(Mandei um PDF.)" : "(Mandei uma foto.)"))
            }
            if !message.raw.isEmpty { content.append(.text(message.raw)) }
            return ChatGPTMessage(message.role, content)
        }
    }
}
