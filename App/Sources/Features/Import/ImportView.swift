import ChatGPT
import DietApplication
import DietDomain
import DietExchange
import SwiftUI

/// Trazer a dieta, com o ChatGPT ligado ao app ou por outra IA, e conferir antes de usar.
struct ImportView: View {
    @Environment(AppModel.self) private var model
    @Environment(ChatGPTSession.self) private var chatGPT
    @Environment(\.dismiss) private var dismiss
    @State private var stage: Stage
    /// O que deu errado na última tentativa com o ChatGPT.
    @State private var problem: ChatGPTProblem?
    /// O último pedido, para tentar de novo.
    @State private var source: DietSource?
    /// O que impediu de ler a resposta colada de outra IA.
    @State private var failure: DietImporter.Failure?
    /// A dieta que está sendo corrigida: se a correção falhar, ela continua na tela.
    @State private var corrected: (diet: Diet, notes: [String])?
    @State private var isReplacing = false
    @State private var isCorrecting = false
    /// Montar do zero pede o ChatGPT: sem ele, primeiro a entrada, depois as perguntas.
    @State private var isCreatingAfterLogin = false
    /// A conferência que vem logo depois da leitura: os cartões saem da caixa.
    @State private var isUnboxing = false
    /// Feita na Conversa: voltar leva para lá.
    private let isFromChat: Bool
    private let startsWithCreation: Bool
    private let startsWithOtherAI: Bool
    let onUse: () -> Void

    /// - Parameter reading: a dieta já pronta para conferir.
    ///   - creating: começa pelas seis perguntas.
    ///   - otherAI: começa pelo pedido para outra IA.
    init(reading: DietReading? = nil, creating: Bool = false, otherAI: Bool = false, onUse: @escaping () -> Void) {
        self.onUse = onUse
        isFromChat = reading != nil
        startsWithCreation = creating
        startsWithOtherAI = otherAI
        _stage = State(initialValue: reading.map { .review($0.diet, notes: $0.notes) } ?? (creating ? .create : otherAI ? .otherAI : .start))
    }

    private enum Stage {
        /// O login ou, depois dele, de onde trazer.
        case start
        case create
        case otherAI
        case reading(DietSource)
        case review(Diet, notes: [String])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            closeButton
            switch stage {
            case .start: start
            case .create:
                if chatGPT.isConnected {
                    CreateStep { ask(.creation($0)) }
                } else {
                    Color.clear.onAppear {
                        isCreatingAfterLogin = true
                        stage = .start
                    }
                }
            case .otherAI:
                RequestStep(current: model.diet, failure: failure, onAnswer: { read($0) }, onRestore: restore)
            case .reading(let source):
                ReadingStep(source: source) { reading in
                    isUnboxing = true
                    go(.review(reading.diet, notes: reading.notes))
                } onProblem: {
                    show($0)
                } onCancel: {
                    leaveReading()
                }
            case .review(let diet, let notes): review(diet, notes)
            }
        }
        .background(Color.ground)
        .foregroundStyle(.ink)
        .onChange(of: chatGPT.isConnected) { _, isConnected in
            if isConnected, isCreatingAfterLogin {
                isCreatingAfterLogin = false
                go(.create)
            }
        }
        .sheet(isPresented: Binding { chatGPT.needsNotice } set: { if !$0 { chatGPT.noticeSeen() } }) { ChatGPTNotice() }
    }

    @ViewBuilder private var closeButton: some View {
        // Lendo, a saída é o "Cancelar"; em outra IA e nas perguntas, volta para o começo.
        let isBack = switch stage { case .otherAI: !startsWithOtherAI; case .create: !startsWithCreation; default: false }
        let isReading = if case .reading = stage { true } else { false }
        Button { if isBack { go(.start) } else { dismiss() } } label: {
            Image(systemName: isBack ? "chevron.left" : "xmark").font(.title3.weight(.semibold))
                .frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.leading, 12)
        .accessibilityLabel(isBack ? "Voltar" : "Fechar")
        .opacity(isReading ? 0 : 1)
        .disabled(isReading)
        .accessibilityHidden(isReading)
    }

    @ViewBuilder private var start: some View {
        if chatGPT.isConnected {
            SourceStep(
                hasDiet: model.diet != nil, problem: problem, onRetry: source.map { source in { ask(source) } }, onRead: { ask($0) }, onProblem: show,
                onCreate: { go(.create) }, onOtherAI: { go(.otherAI) }, onRestore: restore)
        } else {
            ConnectStep(
                problem: problem, onFailure: { failure in withAnimation { problem = failure.map(ChatGPTProblem.init) } },
                onFile: { text in
                    read(text)
                    // Sem dieta no arquivo, o motivo aparece na tela de outra IA, com a correção para copiar.
                    if failure != nil { go(.otherAI) }
                }, onOtherAI: { go(.otherAI) })
        }
    }

    private func review(_ diet: Diet, _ notes: [String]) -> some View {
        ReviewStep(
            diet: diet, notes: notes, news: news(in: diet), problem: problem, onRetry: source.map { source in { ask(source, correcting: corrected) } },
            onUse: { if model.diet == nil { use(diet) } else { isReplacing = true } },
            onCorrect: chatGPT.isConnected ? { isCorrecting = true } : nil,
            backTitle: isFromChat ? "Voltar à conversa" : "Trazer outra",
            unboxes: isUnboxing,
            onBack: {
                if isFromChat { return dismiss() }
                problem = nil
                corrected = nil
                go(.start)
            }
        )
        .alert("Trocar a dieta atual?", isPresented: $isReplacing) {
            Button("Trocar") { use(diet) }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text(replacementNote(diet))
        }
        .sheet(isPresented: $isCorrecting) {
            DietTextSheet(title: "O que corrigir?", prompt: "Exemplo: o jantar é às 20:00", action: "Corrigir com ChatGPT") {
                ask(.correction($0, of: diet), correcting: (diet, notes))
            }
        }
    }

    /// Ao trazer outra dieta, quase tudo é novo, e a lista não diria nada.
    private func news(in diet: Diet) -> [DietNews.Dish] {
        (isFromChat ? model.diet : corrected?.diet).map { DietNews(diet, since: $0).dishes } ?? []
    }

    private var restore: (() -> Void)? {
        model.diary.previousDiet.map { previous in { go(.review(previous, notes: [])) } }
    }

    private func go(_ next: Stage) { withAnimation { stage = next } }

    private func ask(_ source: DietSource, correcting diet: (diet: Diet, notes: [String])? = nil) {
        self.source = source
        corrected = diet
        isUnboxing = false
        problem = nil
        go(.reading(source))
    }

    private func show(_ problem: ChatGPTProblem) {
        self.problem = problem
        leaveReading()
    }

    private func leaveReading() {
        // Se a sessão terminou, a pessoa precisa passar pelo login.
        if let corrected, chatGPT.isConnected { go(.review(corrected.diet, notes: corrected.notes)) } else { go(.start) }
    }

    private func use(_ diet: Diet) {
        model.edit("trocou a dieta") { $0.use(diet, today: $1) }
        onUse()
        dismiss()
    }

    private func replacementNote(_ diet: Diet) -> String {
        let lost = model.preview { $0.use(diet, today: $1) }
        return "A atual fica guardada, e dá para voltar a ela em Importar. Seu histórico continua."
            + (lost.isEmpty ? "" : " A nova não tem \(lost.joinedInPortuguese), que você marcou hoje.")
    }

    private func read(_ answer: String) {
        withAnimation {
            do throws(DietImporter.Failure) {
                stage = .review(try DietImporter.read(answer), notes: [])
                failure = nil
            } catch {
                failure = error
            }
        }
    }
}

/// O corpo rolável e os botões fixos de cada etapa.
struct ImportStep<Content: View, Actions: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(title).display(.largeTitle).accessibilityAddTraits(.isHeader)
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 6) { actions }
                .display(.title3)
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .background(Color.ground)
        }
    }
}
