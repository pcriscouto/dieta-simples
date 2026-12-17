import DietApplication
import DietDomain
import SwiftUI

/// O cartão do "+": o mesmo prato, ainda vazio. Dizer o que foi comido enche o prato aqui mesmo; um toque num prato conhecido
/// já registra.
struct AddingCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let adding: DayStop.Adding
    /// O que a pessoa mais come fora do plano.
    let known: [MealOption]
    /// Com o ChatGPT ligado ao app, dá para falar.
    let canTalk: Bool
    let isCompact: Bool
    /// Fora da tela, o microfone desliga.
    let isOpen: Bool
    let calculator: DishCalculator
    let onAsk: (String) -> Void
    let onTime: (Int) -> Void
    /// Abre "O que você comeu?", para escrever, fotografar ou corrigir.
    let onWrite: () -> Void
    let onEat: (MealOption) -> Void
    @State private var listener = Listener()
    @State private var isListening = false
    @State private var voiceProblem: Listener.Failure?

    private enum Stage { case empty, listening, calculating, done }

    private var stage: Stage {
        if isListening { .listening } else if calculator.request != nil { .calculating } else if calculated != nil { .done } else { .empty }
    }
    private var calculated: MealOption? { calculator.estimate?.dish.option }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TimeLine(moment: adding.moment, minutes: adding.minutes, latest: adding.latest, onPick: onTime)
            Text(title)
                .display(isCompact ? .title2 : .title)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .contentTransition(.opacity)
                .animation(.smooth(duration: 0.2), value: title)
                .accessibilityAddTraits(.isHeader)
            PlateSpace(isCompact: isCompact, showsPlate: !typeSize.isAccessibilitySize || stage == .listening || stage == .calculating) {
                switch stage {
                case .empty: usual
                case .listening, .calculating: EmptyView()
                case .done: result
                }
            } rows: {
            } plate: {
                plate
            }
            actions.padding(.top, 8)
        }
        .modifier(TodayCard(isCompact: isCompact))
        .animation(.snappy, value: stage)
        .task(id: isListening) { if isListening { await LongWork.run(keepsScreenOn: true, listen) } }
        .onChange(of: isOpen) { if !isOpen { isListening = false } }
        .onDisappear { isListening = false }
        .voiceProblem($voiceProblem)
    }

    private var title: String {
        switch stage {
        case .empty: "O que você comeu?"
        case .listening: listener.state == .preparing ? "Preparando" : listener.text.isEmpty ? "Pode falar" : listener.text
        case .calculating: calculator.text.isEmpty ? "Calculando" : calculator.text
        case .done: calculated?.name ?? ""
        }
    }

    // MARK: O prato

    private var plate: some View {
        GeometryReader { proxy in
            let size = proxy.size.width
            Group {
                switch stage {
                case .empty: EmptyPlate()
                case .listening: VoiceOrb(size: size * 0.9, level: listener.level, isPulsing: listener.state != .listening)
                case .calculating: LivingDot(size: size)
                case .done:
                    if let calculated {
                        Plate(dish: calculated, symbol: MealSymbol.at(adding.minutes)).shadow(color: .ink.opacity(0.18), radius: 13, y: 8)
                    }
                }
            }
            .frame(width: size, height: size)
            .transition(.scale(scale: 0.8).combined(with: .opacity))
        }
        .accessibilityHidden(true)
    }

    /// Um toque já registra.
    private var usual: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(known, id: \.slug) { dish in
                Button { onEat(dish) } label: {
                    HStack(spacing: 12) {
                        Plate(dish: dish).frame(width: 44)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(dish.name).font(.callout.weight(.semibold)).lineLimit(2)
                            Text("\(Format.number(dish.kcal)) kcal").font(.subheadline).foregroundStyle(.muted)
                        }
                        .multilineTextAlignment(.leading)
                    }
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Comi \(dish.name.lowercasedFirst), \(Format.number(dish.kcal)) kcal")
            }
        }
    }

    @ViewBuilder private var result: some View {
        if let calculated {
            VStack(alignment: .leading, spacing: 9) {
                DishLines(dish: calculated)
                Text("\(Format.number(calculated.kcal)) kcal").font(.subheadline).foregroundStyle(.muted)
                Text("Calculado com ChatGPT").font(.footnote).foregroundStyle(.muted)
            }
        }
    }

    // MARK: Os botões, sempre no lugar dos de uma refeição

    @ViewBuilder private var actions: some View {
        switch stage {
        case .empty:
            if canTalk {
                main("Falar", symbol: "mic.fill") {
                    calculator.forget()
                    isListening = true
                }
                second("Escrever ou foto", action: onWrite)
            } else {
                main("Escrever", symbol: "pencil", action: onWrite).padding(.bottom, 16)
            }
        case .listening:
            main("Pronto") { listener.finish() }.disabled(listener.state != .listening)
            second("Cancelar") { isListening = false }
        case .calculating: second("Cancelar") { calculator.forget() }
        case .done:
            main("Comi") { if let calculated { onEat(calculated) } }
                .accessibilityLabel("Comi, \(Format.number(calculated?.kcal ?? 0)) kcal")
            second("Corrigir", action: onWrite)
        }
    }

    private func main(_ title: String, symbol: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if let symbol { Image(systemName: symbol) }
                Text(title)
            }
        }
        .display(.title3)
        .buttonStyle(.pill(.filled, height: isCompact ? 50 : 56))
    }

    private func second(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.callout.weight(.semibold))
                .foregroundStyle(.muted)
                .frame(maxWidth: .infinity, minHeight: 46)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    /// A pessoa confere antes de registrar, então o que ela disse já segue para o cálculo.
    private func listen() async {
        defer { VoiceAudio.stop() }
        do {
            let heard = try await listener.listen()
            guard !Task.isCancelled else { return }
            if !heard.isEmpty { onAsk(heard) }
            isListening = false
        } catch {
            // Cancelou e talvez já tenha tocado de novo: a escuta nova não é desta tarefa.
            guard !Task.isCancelled else { return }
            isListening = false
            voiceProblem = error as? Listener.Failure
        }
    }
}

/// Um prato de louça, à espera da comida.
private struct EmptyPlate: View {
    var body: some View {
        GeometryReader { proxy in
            Circle().fill(.white)
                .shadow(color: .ink.opacity(0.16), radius: 13, y: 8)
                .overlay { Circle().inset(by: proxy.size.width * 0.14).stroke(Color.soft, lineWidth: 2) }
                .overlay { Circle().inset(by: proxy.size.width * 0.145).fill(Color.ground.opacity(0.7)) }
        }
    }
}
