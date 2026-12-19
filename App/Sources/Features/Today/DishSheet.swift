import DietDomain
import SwiftUI

/// As metas do dia, para dizer quanto do dia um prato ocupa.
struct DayGoals: Equatable {
    let kcal: Int
    let macros: MacroGoals
}

/// Tudo sobre um prato, num toque no canto da foto: as calorias e de onde vêm, a porção, cada ingrediente com a quantidade
/// e as calorias dele, e quanto do dia os macros ocupam.
struct DishSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let mealName: String
    let minutes: Int
    /// O prato numa porção só.
    let dish: MealOption
    let symbol: String
    let goals: DayGoals?
    /// `nil` quando não dá para mudar: outra coisa no lugar do prato da dieta.
    let onPortion: ((Double) -> Void)?
    /// Vale para o dia: o cartão, a marca e as contas acompanham.
    @State private var portion: Double

    init(mealName: String, minutes: Int, dish: MealOption, symbol: String, goals: DayGoals?, portion: Double, onPortion: ((Double) -> Void)?) {
        (self.mealName, self.minutes, self.dish, self.symbol, self.goals, self.onPortion) = (mealName, minutes, dish, symbol, goals, onPortion)
        _portion = State(initialValue: portion)
    }

    private static let portions: [(value: Double, label: String)] = [(0.5, "½"), (1, "1"), (1.5, "1½"), (2, "2")]

    /// "½", "1½", ou o número como vier.
    static func label(_ portion: Double) -> String {
        portions.first { $0.value == portion }?.label ?? Format.number(portion)
    }

    private var items: [FoodPortion] { dish.portioned(portion).items }
    private var kcal: Int { Int(items.reduce(0) { $0 + $1.kcal }.rounded()) }
    private var macros: Macros { Macros(items) }

    var body: some View {
        FittedSheet {
            VStack(alignment: .leading, spacing: 22) {
                header
                hero
                if onPortion != nil { portionPicker }
                ingredients
                if macros.proteinG > 0 || macros.isComplete { nutrients }
                Text("Valores aproximados, por porção.")
                    .font(.caption)
                    .foregroundStyle(.muted)
                    .frame(maxWidth: .infinity)
            }
            .animation(reduceMotion ? nil : .snappy, value: portion)
        }
    }

    // MARK: Partes

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(mealName) · \(Format.time(minutes))").font(.subheadline.weight(.semibold)).foregroundStyle(.leaf)
                Text(dish.name).dish(.title).accessibilityAddTraits(.isHeader)
            }
            Spacer(minLength: 8)
            Button("Fechar", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly).buttonStyle(.bordered).buttonBorderShape(.circle)
        }
    }

    /// O prato cresce e encolhe com a porção; ao lado, as calorias e de onde elas vêm.
    private var hero: some View {
        HStack(spacing: 18) {
            Plate(dish: dish, symbol: symbol)
                .frame(width: 112, height: 112)
                .shadow(color: .ink.opacity(0.18), radius: 13, y: 8)
                .scaleEffect(min(1.1, 0.62 + portion * 0.38))
                .frame(width: 128, height: 128)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Text(Format.number(kcal)).font(.system(size: 36, weight: .bold, design: .rounded)).contentTransition(.numericText())
                    Text("kcal").font(.subheadline).foregroundStyle(.muted)
                }
                if let split { energy(split) }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(Format.number(kcal)) kcal. \(macros.text)")
        }
    }

    /// A parte de cada macro nas calorias: proteína e carboidrato valem 4 kcal por grama, gordura 9.
    private var split: [(Color, Double, String)]? {
        guard macros.isComplete else { return nil }
        let parts = [macros.proteinG * 4, macros.carbsG * 4, macros.fatG * 9]
        let all = parts.reduce(0, +)
        guard all > 0 else { return nil }
        return zip([Color.protein, .carbs, .fat], zip(parts, ["P", "C", "G"])).map { color, part in
            (color, part.0 / all, "\(part.1) \(Int((part.0 / all * 100).rounded()))%")
        }
    }

    private func energy(_ split: [(Color, Double, String)]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { proxy in
                HStack(spacing: 2) {
                    ForEach(split.indices, id: \.self) { index in
                        split[index].0.frame(width: max(0, (proxy.size.width - 4) * split[index].1))
                    }
                }
            }
            .frame(height: 12)
            .clipShape(.capsule)
            HStack(spacing: 10) {
                ForEach(split.indices, id: \.self) { index in
                    Text(split[index].2).foregroundStyle(split[index].0)
                }
            }
            .font(.caption.weight(.bold))
        }
    }

    private var portionPicker: some View {
        HStack(spacing: 4) {
            ForEach(Self.portions, id: \.value) { option in
                let isOn = option.value == portion
                Button {
                    portion = option.value
                    onPortion?(option.value)
                } label: {
                    Text(option.label)
                        .font(.body.weight(.bold))
                        .foregroundStyle(isOn ? Color.leaf : .ink.opacity(0.8))
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background {
                            if isOn { Capsule().fill(Color.card).shadow(color: .ink.opacity(0.12), radius: 4, y: 2) }
                        }
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(option.label) porção")
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color.soft, in: .capsule)
        .sensoryFeedback(.selection, trigger: portion)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Porção")
    }

    private var ingredients: some View {
        VStack(alignment: .leading, spacing: 4) {
            kicker("Ingredientes")
            let biggest = items.map(\.kcal).max() ?? 1
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                HStack(spacing: 12) {
                    // O ponto mostra o peso do alimento no prato, na cor do que ele mais tem.
                    Circle()
                        .fill(color(of: item))
                        .frame(width: dot(item, biggest), height: dot(item, biggest))
                        .frame(width: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.name).font(.subheadline.weight(.semibold))
                        Text(item.amount.text).font(.footnote).foregroundStyle(.muted).contentTransition(.numericText())
                    }
                    Spacer(minLength: 8)
                    Text("\(Format.number(Int(item.kcal.rounded()))) kcal")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.ink.opacity(0.8))
                        .contentTransition(.numericText())
                }
                .frame(minHeight: 52)
                .overlay(alignment: .bottom) { if index < items.count - 1 { Hairline() } }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private var nutrients: some View {
        VStack(alignment: .leading, spacing: 12) {
            kicker("Macros")
            bar("Proteína", macros.proteinG, goals?.macros.proteinG, .protein)
            if macros.isComplete {
                bar("Carboidrato", macros.carbsG, goals?.macros.carbsG, .carbs)
                bar("Gordura", macros.fatG, goals?.macros.fatG, .fat)
            }
            if let goal = goals?.kcal, goal > 0 { bar("Calorias", Double(kcal), Double(goal), .leaf, unit: "kcal") }
        }
    }

    /// Quanto do dia o prato ocupa; sem meta, só a quantidade.
    private func bar(_ name: String, _ value: Double, _ goal: Double?, _ color: Color, unit: String = "g") -> some View {
        let share = goal.map { $0 > 0 ? value / $0 : 0 }
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(name).font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(Text("\(Format.number(Int(value.rounded()))) \(unit)").bold())\(share.map { Text("  \(Int(($0 * 100).rounded()))% do dia").foregroundStyle(.muted) } ?? Text(""))")
                    .font(.subheadline)
                    .contentTransition(.numericText())
            }
            if let share {
                Capsule().fill(Color.soft)
                    .frame(height: 8)
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            Capsule().fill(color).frame(width: proxy.size.width * min(share, 1))
                        }
                    }
                    .clipShape(.capsule)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func kicker(_ text: String) -> some View {
        Text(text.uppercased()).font(.caption.weight(.bold)).tracking(0.5).foregroundStyle(.muted)
    }

    // MARK: Contas

    private func dot(_ item: FoodPortion, _ biggest: Double) -> CGFloat {
        guard biggest > 0 else { return 10 }
        return 10 + 16 * sqrt(max(item.kcal, 0) / biggest)
    }

    private func color(of item: FoodPortion) -> Color {
        guard item.kcal >= 30, let carbs = item.carbsG, let fat = item.fatG else { return .leaf }
        let protein = item.proteinG * 4, carbsKcal = carbs * 4, fatKcal = fat * 9
        if protein >= carbsKcal, protein >= fatKcal { return .protein }
        return carbsKcal >= fatKcal ? .carbs : .fat
    }
}
