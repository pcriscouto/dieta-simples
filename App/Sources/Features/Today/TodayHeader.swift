import DietDomain
import SwiftUI

/// O dia e o cardápio, de um lado; as calorias, do outro. Cada lado é um botão.
struct TodayHeader: View {
    let title: String
    /// `nil` num dia sem cardápio.
    let day: DayOverview?
    /// Com as calorias abertas, o cabeçalho dá lugar a elas.
    let isHidden: Bool
    /// Muda o dia ou o cardápio.
    let onOpen: () -> Void
    /// Abre as calorias, com proteína, carboidrato e gordura.
    let onCalories: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).display(.title2)
                    HStack(spacing: 5) {
                        Text(day?.plan.name ?? "Sem cardápio")
                        Image(systemName: "chevron.down").imageScale(.small).fontWeight(.semibold)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.muted)
                }
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
                .contentShape(.rect)
            }
            .accessibilityLabel("\(title), \(day?.plan.name ?? "sem cardápio")")
            .accessibilityHint("Muda o dia ou o cardápio")
            if let day { calories(day) }
        }
        .buttonStyle(.plain)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 4)
        .opacity(isHidden ? 0 : 1)
        .animation(.easeOut(duration: 0.14), value: isHidden)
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

/// Uma refeição que acabou de ser marcada, enquanto dá para voltar atrás.
struct MealUndo: Equatable {
    let id = UUID()
    let text: String
    let meal: DayOverview.MealEntry.ID
    let day: CalendarDay
}

/// Por cima do cabeçalho, para não tapar a próxima refeição.
struct UndoBar: View {
    let undo: MealUndo
    let onUndo: () -> Void

    var body: some View {
        HStack {
            Text(undo.text).font(.callout.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 8)
            Button(action: onUndo) {
                Text("Desfazer").font(.callout.weight(.bold)).padding(.horizontal, 14).frame(minHeight: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(.leading, 20)
        .padding(.trailing, 6)
        .frame(minHeight: 50)
        .foregroundStyle(.white)
        .background(.ink, in: .rect(cornerRadius: 25))
    }
}
