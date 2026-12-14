import DietDomain
import SwiftUI

/// O dia, o cardápio e as calorias. Tocar muda o dia ou o cardápio.
struct TodayHeader: View {
    let title: String
    /// `nil` num dia sem cardápio.
    let day: DayOverview?
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title).display(.title2)
                    HStack(spacing: 5) {
                        Text(day?.plan.name ?? "Sem cardápio")
                        Image(systemName: "chevron.down").imageScale(.small).fontWeight(.semibold)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.muted)
                }
                Spacer(minLength: 12)
                if let day {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(Format.number(day.kcalEaten))
                            .display(.title2)
                            .contentTransition(.numericText(value: Double(day.kcalEaten)))
                        Text("de \(Format.number(day.kcalGoal)) kcal").font(.subheadline).foregroundStyle(.muted)
                    }
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 4)
            .frame(minHeight: 48)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityHint("Muda o dia ou o cardápio")
    }

    private var label: String {
        guard let day else { return "\(title), sem cardápio" }
        return "\(title), \(day.plan.name), \(Format.number(day.kcalEaten)) de \(Format.number(day.kcalGoal)) kcal"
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
