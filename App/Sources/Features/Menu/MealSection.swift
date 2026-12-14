import DietDomain
import SwiftUI

/// Uma refeição do cardápio com os pratos lado a lado, para escolher o preferido.
struct MealSection: View {
    let meal: Meal
    let vitamins: [String]
    let onPrefer: (Int) -> Void
    /// Sem posição, a refeição; com ela, um dos pratos.
    let onEdit: (Int?) -> Void

    private let columns = Array(repeating: GridItem(spacing: 8, alignment: .top), count: 2)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(meal.name).display(.title3).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { onEdit(nil) } label: {
                    HStack(spacing: 8) {
                        Text(Format.time(meal.minutes)).display(.body)
                        Image(systemName: "pencil").font(.subheadline.weight(.semibold)).foregroundStyle(.leaf)
                    }
                }
                .buttonStyle(.pill(.soft, height: 44, fullWidth: false))
                .accessibilityLabel("Editar \(meal.name), \(Format.time(meal.minutes))")
            }
            LazyVGrid(columns: columns, spacing: 8) {
                ForEach(Array(meal.options.enumerated()), id: \.offset) { index, option in
                    DishCard(dish: option, isOn: index == meal.preferredIndex) {
                        if index != meal.preferredIndex { withAnimation(.snappy) { onPrefer(index) } }
                    } onEdit: {
                        onEdit(index)
                    }
                }
                // Com um prato só, os ingredientes ocupam o lugar do segundo.
                if meal.options.count == 1 {
                    summary
                        .padding(8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
            }
            if meal.options.count > 1 { summary.font(.subheadline) }
            if !vitamins.isEmpty {
                Label(vitamins.joinedInPortuguese, systemImage: "pills.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.leaf)
            }
        }
        .padding(.vertical, 18)
        .overlay(alignment: .bottom) { Hairline() }
    }

    private var summary: some View {
        Text(meal.options[meal.preferredIndex].summary).foregroundStyle(.muted)
    }
}
