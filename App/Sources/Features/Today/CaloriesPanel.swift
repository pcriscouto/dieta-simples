import DietDomain
import SwiftUI

/// As calorias do dia abertas: o prato que se completa e, ao lado, proteína, carboidrato e gordura.
/// Nasce do número do cabeçalho e flutua por cima da tela, sem empurrar nada.
struct CaloriesPanel: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    let day: DayOverview
    /// Os traços se enchem depois que o painel abre.
    @State private var isFilled = false

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 20)) : AnyLayout(HStackLayout(spacing: 24))
        VStack(alignment: .leading, spacing: 14) {
            layout {
                plate
                VStack(spacing: 15) {
                    macro(.protein, day.macrosEaten.proteinG, day.macroGoals.proteinG, order: 1)
                    macro(.carbs, day.macrosEaten.carbsG, day.macroGoals.carbsG, order: 2)
                    macro(.fat, day.macrosEaten.fatG, day.macroGoals.fatG, order: 3)
                }
            }
            // Só o que os traços não mostram: o porquê do "+".
            if !day.macrosEaten.isComplete {
                Text("+ \(day.macrosEaten.unknown.map(\.lowercasedFirst).joinedInPortuguese)")
                    .font(.footnote).foregroundStyle(.muted)
                    .accessibilityLabel("Falta saber de \(day.macrosEaten.unknown.joinedInPortuguese)")
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular, in: .rect(cornerRadius: 32))
        .onAppear { isFilled = true }
    }

    private var plate: some View {
        ZStack {
            Circle().fill(Color.card).shadow(color: .ink.opacity(0.12), radius: 12, y: 6)
            Circle().inset(by: 9).stroke(Color.soft, lineWidth: 6)
            Circle().inset(by: 9)
                .trim(from: 0, to: isFilled ? share(Double(day.kcalEaten), of: Double(day.kcalGoal)) : 0)
                .stroke(Color.leaf, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(day.kcalEaten > 0 ? 1 : 0)
                .animation(fill(order: 0), value: isFilled)
            VStack(spacing: 0) {
                Text(Format.number(day.kcalEaten)).display(.title)
                Text("de \(Format.number(day.kcalGoal)) kcal").font(.footnote).foregroundStyle(.muted)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(22)
        }
        .frame(width: 132, height: 132)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Format.number(day.kcalEaten)) de \(Format.number(day.kcalGoal)) kcal")
    }

    private func macro(_ measure: Measure, _ eaten: Double, _ goal: Double?, order: Int) -> some View {
        // Com um alimento desconhecido, o que se sabe é só um mínimo.
        let name = measure.name
        let isMinimum = day.macrosEaten.isMinimum(measure)
        let amount = Format.number(Int(eaten.rounded())) + (isMinimum ? "+" : "")
        let total = goal.map { "de \(Format.grams($0))" } ?? "g"
        return VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(name).font(.subheadline)
                Spacer(minLength: 0)
                Text("\(Text(amount).fontWeight(.semibold)) \(Text(total).foregroundStyle(.muted))")
                    .font(.system(.subheadline, design: .rounded))
                    .monospacedDigit()
            }
            GeometryReader { proxy in
                Capsule().fill(Color.ink.opacity(0.1))
                    .overlay(alignment: .leading) {
                        Capsule().fill(Color.leaf).frame(width: proxy.size.width * (isFilled ? share(eaten, of: goal) : 0))
                    }
                    .clipShape(.capsule)
            }
            .frame(height: 4)
            .animation(fill(order: order), value: isFilled)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue("\(isMinimum ? "pelo menos " : "")\(Format.grams(eaten))\(goal.map { " de \(Format.grams($0))" } ?? "")")
    }

    /// Um traço depois do outro.
    private func fill(order: Int) -> Animation? {
        reduceMotion ? nil : .spring(duration: 0.8, bounce: 0.1).delay(0.12 + Double(order) * 0.07)
    }

    private func share(_ eaten: Double, of goal: Double?) -> Double {
        guard let goal, goal > 0 else { return 0 }
        return min(eaten / goal, 1)
    }
}
