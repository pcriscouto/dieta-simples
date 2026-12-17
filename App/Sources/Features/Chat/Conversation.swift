import ChatGPT
import DietApplication
import DietDomain
import DietExchange
import UIKit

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
        /// Foi falada: a resposta também é.
        var isSpoken = false
        var attachment: Attachment?
        var answer: ChatAnswer?
        /// O dia da resposta: o que a pessoa contou que comeu entra nele, mesmo depois da meia-noite.
        var day: CalendarDay?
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
    private(set) var problem: ChatGPTProblem?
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
        (messages, arriving, problem, draft, attachment) = ([], nil, nil, "", nil)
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
        (arriving, problem) = ("", nil)
        task = Task { await LongWork.run { await answer(chatGPT, model) } }
    }

    /// Fica o que já chegou. Se não chegou nada, a pergunta volta para o campo.
    func stop() {
        task?.cancel()
        let text = arriving ?? ""
        arriving = nil
        if !text.isEmpty {
            messages.append(Message(role: .assistant, raw: text, answer: ChatAnswer(text, diet: nil, own: [])))
        } else if let last = messages.popLast() {
            if draft.isEmpty { draft = last.raw }
            attachment = attachment ?? last.attachment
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
        let instructions = ChatContext.instructions(
            model.diary, days: model.lastDays(30), minutes: minutes, own: own, sharing: sharing)
            + (messages.last?.isSpoken == true ? VoicePrompt.aloud : "")
        do {
            let text = try await chatGPT.respond(instructions: instructions, messages: history) { [weak self] text in
                if self?.arriving != nil, !Task.isCancelled { self?.arriving = ChatAnswer.text(of: text) }
            }
            guard !Task.isCancelled else { return }
            let answer = ChatAnswer(
                text, diet: sharing.diet ? model.diet : nil, own: own, today: sharing.diet ? model.diary.overview(of: day) : nil,
                now: model.time(on: day) ?? minutes)
            arriving = nil
            messages.append(Message(role: .assistant, raw: text, answer: answer, day: day))
        } catch {
            guard !Task.isCancelled else { return }
            arriving = nil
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
