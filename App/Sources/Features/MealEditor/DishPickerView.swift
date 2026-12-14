import DietDomain
import SwiftUI

/// Um prato que a dieta já tem, com um toque, ou um novo.
struct DishPickerView: View {
    @Environment(\.dismiss) private var dismiss
    let dishes: [MealOption]
    let onPick: (MealOption) -> Void
    let onCreate: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Adicionar prato").display(.title2).accessibilityAddTraits(.isHeader)
                Button {
                    dismiss()
                    onCreate()
                } label: {
                    Label("Criar um prato novo", systemImage: "plus")
                }
                .font(.body.weight(.semibold))
                .buttonStyle(.pill(.filled))
                if !dishes.isEmpty {
                    Text("Ou use um da sua dieta").font(.subheadline.weight(.semibold)).foregroundStyle(.muted)
                }
                LazyVStack(spacing: 0) {
                    ForEach(dishes, id: \.slug) { dish in
                        Button {
                            onPick(dish)
                            dismiss()
                        } label: {
                            HStack(spacing: 14) {
                                Plate(dish: dish).frame(width: 56)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(dish.name).font(.body.weight(.semibold))
                                    Text("\(Format.number(dish.kcal)) kcal").font(.subheadline).foregroundStyle(.muted)
                                }
                                .multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 10)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        Hairline()
                    }
                }
            }
            .padding(20)
            .padding(.top, 10)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(.white)
        .foregroundStyle(.ink)
    }
}
