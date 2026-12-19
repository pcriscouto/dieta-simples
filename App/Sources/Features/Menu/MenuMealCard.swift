import DietDomain
import SwiftUI

/// Uma refeição do cardápio: a hora, o nome, as vitaminas e os pratos dela lado a lado. O toque abre os pratos; o lápis, o editor.
struct MenuMealCard: View {
    let meal: Meal
    /// "menos ter", quando ela não vale em todos os dias do cardápio.
    var days: String?
    /// As que vão junto com ela.
    var vitamins: [String] = []
    var onEdit: (() -> Void)?
    let onOpen: () -> Void

    private var dish: MealOption { meal.options[meal.preferredIndex] }
    /// O padrão primeiro.
    private var order: [Int] { [meal.preferredIndex] + meal.options.indices.filter { $0 != meal.preferredIndex } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 10) {
                Button(action: onOpen) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(Format.time(meal.minutes)).font(.subheadline.weight(.bold)).foregroundStyle(.leaf).monospacedDigit().fixedSize()
                        VStack(alignment: .leading, spacing: 0) {
                            Text(meal.name).display(.headline).foregroundStyle(.ink).lineLimit(2)
                            if let days { Text(days).font(.caption.weight(.semibold)).foregroundStyle(.muted) }
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(label)
                .accessibilityHint("Abre os pratos desta refeição")
                if let onEdit {
                    Button(action: onEdit) {
                        Image(systemName: "pencil")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.leaf)
                            .frame(width: 36, height: 36)
                            .background(Color.soft, in: .circle)
                            .frame(width: 44, height: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Editar \(meal.name.lowercasedFirst)")
                }
            }
            if !vitamins.isEmpty {
                FlowLayout {
                    ForEach(vitamins, id: \.self) { name in
                        Label(name, systemImage: "pills.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.beet)
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.beet.opacity(0.08), in: .capsule)
                            .overlay { Capsule().strokeBorder(Color.beet.opacity(0.35), lineWidth: 1) }
                    }
                }
                .accessibilityHidden(true)
            }
            Button(action: onOpen) {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 14) {
                        ForEach(order, id: \.self) { index in
                            let option = meal.options[index]
                            VStack(spacing: 6) {
                                Plate(dish: option, symbol: meal.symbol).frame(width: 68, height: 68)
                                    .shadow(color: .ink.opacity(0.1), radius: 5, y: 3)
                                Text(option.name)
                                    .font(.caption)
                                    .foregroundStyle(.ink)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(2)
                                    .frame(width: 84)
                            }
                        }
                    }
                    .padding(.horizontal, 2)
                }
                .scrollIndicators(.hidden)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHidden(true)
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: .rect(cornerRadius: 26))
        .shadow(color: .ink.opacity(0.05), radius: 14, y: 6)
    }

    private var label: String {
        var text = "\(meal.name), \(Format.time(meal.minutes))" + (days.map { " · \($0)" } ?? "") + ", \(dish.name)"
        let others = order.dropFirst().map { meal.options[$0].name }
        if !others.isEmpty { text += ", ou \(others.joinedInPortuguese)" }
        if !vitamins.isEmpty { text += ", com \(vitamins.joinedInPortuguese)" }
        return text
    }
}
