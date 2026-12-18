import DietDomain
import SwiftUI

/// Numa linha só, para o prato ficar com o resto da tela: a data abre o histórico, o ícone troca o cardápio do dia e o número
/// abre as calorias.
struct TodayHeader: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let shortTitle: String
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

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onHistory) {
                HStack(spacing: 6) {
                    Text(typeSize.isAccessibilitySize ? shortTitle : title).display(.title2)
                    chevron
                }
                .frame(minHeight: 48)
                .contentShape(.rect)
            }
            .accessibilityLabel(title)
            .accessibilityHint("Mostra o que você comeu em cada dia")
            if let plan = day?.plan, plans.count > 1 { switcher(plan) }
            Spacer(minLength: 0)
            if let day { calories(day) }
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
            HStack(spacing: 6) {
                Group {
                    // Dois cardápios do mesmo tipo teriam o mesmo ícone.
                    if let letter = plan.letter(among: plans) {
                        Text(letter).display(.title3)
                    } else {
                        Image(systemName: plan.symbol).font(.title3.weight(.medium))
                    }
                }
                .foregroundStyle(.leaf)
                .contentTransition(.opacity)
                chevron
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(.white, in: .capsule)
            .contentShape(.capsule)
        }
        .fixedSize()
        .accessibilityLabel(plan.name)
        .accessibilityHint("Troca o cardápio do dia")
    }

    private func calories(_ day: DayOverview) -> some View {
        Button(action: onCalories) {
            VStack(alignment: .trailing, spacing: 0) {
                Text(Format.number(day.kcalEaten))
                    .display(.title2)
                    .contentTransition(.numericText(value: Double(day.kcalEaten)))
                Text("de \(Format.number(day.kcalGoal)) kcal").font(.subheadline).foregroundStyle(.muted)
            }
            .frame(minWidth: 88, minHeight: 48, alignment: .topTrailing)
            .contentShape(.rect)
        }
        .layoutPriority(1)
        .accessibilityLabel("Calorias, \(Format.number(day.kcalEaten)) de \(Format.number(day.kcalGoal)) kcal")
        .accessibilityHint("Mostra proteína, carboidrato e gordura")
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
