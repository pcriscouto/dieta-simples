import DietDomain
import SwiftUI

struct NewVitaminView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var dose = ""
    @State private var meal = MealType.breakfast
    let onAdd: (_ name: String, _ dose: String, _ meal: MealType) -> Void

    private let meals: [(type: MealType, title: String)] = [
        (.breakfast, "Café"), (.lunch, "Almoço"), (.dinner, "Jantar"),
    ]
    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var cleanDose: String { dose.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        FittedSheet {
            VStack(alignment: .leading, spacing: 16) {
                Text("Nova vitamina").display(.title2)
                field("Nome", "Magnésio", text: $name)
                field("Dose", "1 cápsula", text: $dose)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Tomar com").font(.subheadline.weight(.semibold))
                    mealPicker
                }
                Button("Adicionar") {
                    withAnimation { onAdd(cleanName, cleanDose.isEmpty ? "1 dose" : cleanDose, meal) }
                    dismiss()
                }
                .display(.title3)
                .buttonStyle(.pill(.filled))
                .disabled(cleanName.isEmpty)
                .opacity(cleanName.isEmpty ? 0.4 : 1)
            }
        }
    }

    private var mealPicker: some View {
        HStack(spacing: 4) {
            ForEach(meals, id: \.type) { item in
                Button(item.title) { meal = item.type }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.pill(item.type == meal ? .filled : .plain, height: 46))
                    .accessibilityAddTraits(item.type == meal ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Color.soft, in: .capsule)
    }

    private func field(_ title: String, _ prompt: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold)).accessibilityHidden(true)
            TextField(title, text: text, prompt: Text(prompt))
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
                .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.muted.opacity(0.7), lineWidth: 1.5) }
        }
    }
}
