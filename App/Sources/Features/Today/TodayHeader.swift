import DietDomain
import SwiftUI

/// Numa linha só, para o prato ficar com o resto da tela: a data abre o histórico, o ícone troca o cardápio do dia e o número
/// abre as calorias.
struct TodayHeader: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let shortTitle: String
    /// "Hoje", "Ontem" ou o dia da semana, grande.
    let name: String
    /// "sexta, 18 de dezembro", pequeno, em cima.
    let date: String
    /// A chave do dia mostrado: ao mudar, o nome e a data viram como folhinha.
    var dayKey = ""
    let water: (amount: Int, goal: Int)
    let onDrink: (Int) -> Void
    let onWater: () -> Void
    /// `nil` num dia sem cardápio.
    let day: DayOverview?
    /// Os cardápios do dia. Com um só, não há o que trocar.
    let plans: [DayPlan]
    /// Com as calorias abertas, o cabeçalho dá lugar a elas.
    let isHidden: Bool
    let onHistory: () -> Void
    let onPlan: () -> Void
    /// Abre as calorias, com proteína, carboidrato e gordura.
    let onCalories: () -> Void
    /// A barra de desfazer está por cima: só o anel fica à vista, para receber as calorias do prato.
    var isCovered = false
    /// As calorias de antes, enquanto as do prato marcado ainda estão a caminho.
    var heldKcal: Int?
    /// Muda a cada leva de calorias que chega: o anel dá um pulo.
    var arrivals = 0
    var places: PlatePlaces?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // A data inteira em cima, pequena. Ela e o dia grande abrem o histórico; para o VoiceOver, só o botão do dia.
            HStack(spacing: 4) {
                DayFlip(day: dayKey, delay: 0.07) {
                    Text(typeSize.isAccessibilitySize ? shortTitle : date).font(.subheadline.weight(.semibold)).foregroundStyle(.muted)
                }
                chevron
            }
            .contentShape(.rect)
            .onTapGesture(perform: onHistory)
            .accessibilityHidden(true)
            .opacity(isCovered ? 0 : 1)
            HStack(alignment: .center, spacing: 8) {
                Group {
                    Button(action: onHistory) {
                        DayFlip(day: dayKey) {
                            Text(name).font(.system(.largeTitle, design: .rounded, weight: .bold))
                        }
                        .frame(minHeight: 48).contentShape(.rect)
                    }
                    .accessibilityLabel(title)
                    .accessibilityHint("Mostra o que você comeu em cada dia")
                    if let plan = day?.plan, plans.count > 1 { switcher(plan) }
                    Spacer(minLength: 0)
                    WaterPill(amount: water.amount, goal: water.goal, onAdd: onDrink, onOpen: onWater)
                        // Outro dia, outra pílula: trocar de dia não é um gole, e a gota não cai.
                        .id(dayKey)
                }
                .opacity(isCovered ? 0 : 1)
                .accessibilityHidden(isCovered)
                if let day { calories(day) }
            }
        }
        .buttonStyle(.plain)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 4)
        // Três coisas numa linha: a letra só cresce até onde cabe.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .opacity(isHidden ? 0 : 1)
        .animation(.easeOut(duration: 0.14), value: isHidden)
    }

    private var chevron: some View {
        Image(systemName: "chevron.down").font(.footnote.weight(.bold)).foregroundStyle(.leaf)
    }

    private func switcher(_ plan: DayPlan) -> some View {
        Button(action: onPlan) {
            Group {
                // Dois cardápios do mesmo tipo teriam o mesmo ícone.
                if let letter = plan.letter(among: plans) {
                    Text(letter).font(.headline)
                } else {
                    Image(systemName: plan.symbol).font(.body.weight(.semibold))
                }
            }
            .foregroundStyle(.leaf)
            .contentTransition(.symbolEffect(.replace))
            .frame(width: 36, height: 36)
            .background(Color.leaf.opacity(0.1), in: .circle)
            .frame(width: 44, height: 48)
            .contentShape(.circle)
        }
        .fixedSize()
        .accessibilityLabel(plan.name)
        .accessibilityHint("Troca o cardápio do dia")
    }

    /// O anel das calorias, com a porcentagem no meio.
    private func calories(_ day: DayOverview) -> some View {
        let level = Double(heldKcal ?? day.kcalEaten) / Double(max(day.kcalGoal, 1))
        return Button(action: onCalories) {
            ZStack {
                // A borda de terracota do prato da logo, enchendo com o que foi comido.
                Circle().stroke(Color.clay.opacity(0.16), lineWidth: 3.5)
                Circle()
                    .trim(from: 0, to: min(level, 1))
                    .stroke(Color.clay, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(duration: 0.8), value: level)
                Text("\(Int((level * 100).rounded()))%")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .contentTransition(.numericText(value: level))
                    .minimumScaleFactor(0.6)
            }
            .frame(width: 44, height: 44)
            .paperCircle()
            .contentShape(.circle)
            .keyframeAnimator(initialValue: 1.0, trigger: arrivals) { ring, scale in
                ring.scaleEffect(scale)
            } keyframes: { _ in
                SpringKeyframe(1.14, duration: 0.12)
                SpringKeyframe(1, duration: 0.4, spring: .bouncy)
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(PlatePlaces.space)) } action: { places?.ring = $0 }
        .layoutPriority(1)
        .accessibilityLabel("Calorias, \(Format.number(day.kcalEaten)) de \(Format.number(day.kcalGoal)) kcal")
        .accessibilityHint("Mostra proteína, carboidrato e gordura")
    }
}

extension TodayHeader {
    func covered(_ isCovered: Bool, heldKcal: Int?, arrivals: Int, places: PlatePlaces) -> TodayHeader {
        var header = self
        (header.isCovered, header.heldKcal, header.arrivals, header.places) = (isCovered, heldKcal, arrivals, places)
        return header
    }
}

/// O que acabou de ser marcado, enquanto dá para voltar atrás.
struct MealUndo: Equatable {
    enum Action: Equatable {
        case settled(DayOverview.MealEntry.ID)
        /// Uma comida fora do plano.
        case added(Extra)
        case removed(Extra)
        /// "Segui o plano" num dia que passou.
        case followed(Diary.Followed)
    }

    let id = UUID()
    let text: String
    let action: Action
    let day: CalendarDay
    /// As que faltavam nela: a tela já passou para a próxima refeição.
    var vitamins: [DayOverview.VitaminEntry] = []
}

/// Por cima do cabeçalho, para não tapar a próxima refeição. Com vitaminas pendentes, elas tomam o lugar do texto: o prato
/// que pousou na faixa já diz que a refeição foi marcada. Um toque fora dos botões fecha a barra e devolve o cabeçalho na hora,
/// sem desfazer nada.
struct UndoBar: View {
    let undo: MealUndo
    let isTaken: Bool
    let onTake: () -> Void
    let onUndo: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack {
            if undo.vitamins.isEmpty {
                Text(undo.text).font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            } else {
                vitamins
            }
            Spacer(minLength: 8)
            Button(action: onUndo) {
                Text("Desfazer").font(.callout.weight(.bold)).padding(.horizontal, 14).frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, undo.vitamins.isEmpty ? 20 : 12)
        .padding(.trailing, 6)
        .frame(minHeight: 50)
        .foregroundStyle(.white)
        .background(.ink, in: .rect(cornerRadius: 25))
        .contentShape(.rect(cornerRadius: 25))
        .onTapGesture(perform: onDismiss)
        .accessibilityAction(.escape, onDismiss)
        .accessibilityAction(named: "Fechar", onDismiss)
    }

    private var vitamins: some View {
        let names = undo.vitamins.map(\.vitamin.name).joinedInPortuguese
        return Button(action: onTake) {
            HStack(spacing: 9) {
                Image(systemName: isTaken ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .contentTransition(.symbolEffect(.replace))
                Text(names).font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .allowsHitTesting(!isTaken)
        .accessibilityLabel("Tomei \(names)")
        .accessibilityValue(isTaken ? "Tomada" : "Não tomada")
    }
}
