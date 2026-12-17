import ChatGPT
import DietDomain
import DietExchange
import Foundation

/// O ChatGPT lendo, montando ou mudando uma dieta. Continua com outra tela aberta e retoma de onde a internet caiu.
@Observable
final class DietWork {
    enum Stage {
        case idle, running
        case failed(ChatGPTProblem)
        case ready(DietReading)
        case used
    }

    private(set) var stage = Stage.idle
    private(set) var source: DietSource?
    private(set) var progress = DietProgress()
    /// A que a pessoa passou a usar: pode ter sido corrigida na conferência.
    private(set) var used: Diet?
    /// "cerca de 2 min". `nil` enquanto não dá para saber.
    private(set) var left: String?
    /// A dieta já chegou e está sendo corrigida.
    private(set) var isCorrecting = false
    /// O iOS deixa continuar fora do app.
    private(set) var isContinued = false
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var continued: ContinuedWork?
    /// O que já chegou: inteira ou até onde a internet deixou.
    @ObservationIgnored private var answer: (text: String, isWhole: Bool)?
    /// O tempo gasto escrevendo, sem contar as paradas.
    @ObservationIgnored private var spent = Duration.zero

    var before: Diet? { source?.before }
    var isRunning: Bool { if case .running = stage { true } else { false } }
    var reading: DietReading? { if case .ready(let reading) = stage { reading } else { nil } }
    var problem: ChatGPTProblem? { if case .failed(let problem) = stage { problem } else { nil } }
    /// Parou com uma parte pronta: dá para continuar dali.
    var canContinue: Bool { problem?.canRetry == true && progress.foods >= 3 }
    /// De 0 a 1. `nil` sem uma dieta de antes para comparar.
    var share: Double? {
        switch stage {
        case .ready, .used: 1
        default: before.map { DietPace($0).share(of: progress) }
        }
    }

    /// "7 de 15", "12 alimentos"
    var count: String {
        let total = before.map { DietPace($0).meals }
        if let reading {
            let meals = reading.diet.plans.reduce(0) { $0 + $1.meals.count }
            return meals == total ? "\(meals) de \(meals)" : meals.counted("refeição", "refeições")
        }
        if isCorrecting { return "Ajustando os detalhes" }
        let ready = progress.ready
        guard ready > 0 else { return progress.foods > 1 ? "\(progress.foods) alimentos" : "Começando" }
        return total.map { ready <= $0 ? "\(ready) de \($0)" : nil }.flatMap { $0 } ?? ready.counted("refeição", "refeições")
    }

    func start(_ source: DietSource, with chatGPT: ChatGPTSession) {
        cancel()
        self.source = source
        run(chatGPT)
    }

    func resume(with chatGPT: ChatGPTSession) {
        guard problem != nil else { return }
        run(chatGPT)
    }

    func cancel() {
        work?.cancel()
        continued?.finish(false)
        (work, continued, answer, spent) = (nil, nil, nil, .zero)
        (stage, source, used, progress, left, isCorrecting, isContinued) = (.idle, nil, nil, DietProgress(), nil, false, false)
    }

    func markUsed(_ diet: Diet?) {
        guard reading != nil else { return }
        (stage, used) = (.used, diet)
    }

    private func run(_ chatGPT: ChatGPTSession) {
        guard let source else { return }
        (stage, left) = (.running, nil)
        continued = ContinuedWork(title: source.before == nil ? source.opening : source.title, detail: count) { [weak self] in
            guard let self, self.isRunning else { return }
            self.work?.cancel()
            self.stage = .failed(ChatGPTProblem(paused: "O iPhone parou o pedido."))
        }
        isContinued = continued != nil
        work = Task { await LongWork.run(keepsScreenOn: continued == nil) { await self.read(source, chatGPT) } }
    }

    private func read(_ source: DietSource, _ chatGPT: ChatGPTSession) async {
        let pulse = Task { await beat() }
        defer { pulse.cancel() }
        do {
            let reading = try await DietReading.read { try await self.ask($0, source, chatGPT) }
            guard !Task.isCancelled else { return }
            (stage, isCorrecting) = (.ready(reading), false)
            continued?.update(1, "Pronta para conferir")
            continued?.finish(true)
        } catch {
            // Cancelar já arrumou a tela.
            guard !Task.isCancelled else { return }
            (stage, isCorrecting) = (.failed(ChatGPTProblem(error)), false)
            if case DietReading.Failure.invalid = error { answer = nil }
            continued?.finish(false)
        }
        continued = nil
    }

    private func ask(_ correction: String?, _ source: DietSource, _ chatGPT: ChatGPTSession) async throws -> String {
        isCorrecting = correction != nil
        if correction == nil, let answer, answer.isWhole { return answer.text }
        let kept = correction == nil ? answer.flatMap { DietResumption.kept(of: $0.text) } : nil
        // A correção leva a dieta já lida, sem mandar o PDF ou as fotos de novo.
        var messages = [ChatGPTMessage(.user, correction.map { [.text($0)] } ?? source.input)]
        if let kept {
            messages += [ChatGPTMessage(.assistant, [.text(kept)]), ChatGPTMessage(.user, [.text(DietResumption.request(after: kept))])]
        } else if correction == nil {
            (progress, spent) = (DietProgress(), .zero)
        }
        let whole = { (text: String) in kept.map { DietResumption.join($0, text) } ?? text }
        let pace = source.before.map(DietPace.init)
        let already = spent
        var began: ContinuousClock.Instant?
        var shown = 0
        let text = try await chatGPT.respond(instructions: source.instructions, messages: messages) { text in
            guard !Task.isCancelled, correction == nil, self.isRunning else { return }
            let start = began ?? .now
            began = start
            self.answer = (whole(text), false)
            self.spent = already + start.duration(to: .now)
            guard text.utf8.count - shown > 300 else { return }
            shown = text.utf8.count
            self.progress = DietProgress(whole(text))
            self.left = pace?.left(self.progress, elapsed: self.spent / .seconds(1))
        }
        if correction == nil {
            answer = (whole(text), true)
            progress = DietProgress(whole(text))
        }
        return correction == nil ? whole(text) : text
    }

    /// Leva o andamento para a tela bloqueada. Enquanto o ChatGPT só pensa, sobe um pouco por segundo, até 4%.
    private func beat() async {
        var seconds = 0.0
        while (try? await Task.sleep(for: .seconds(1))) != nil {
            seconds += 1
            let share = share ?? Double(progress.ready) / Double(progress.ready + 4)
            continued?.update(min(seconds / 1000, 0.04) + share * 0.95, [count, left].compactMap { $0 }.joined(separator: ", "))
        }
    }
}
