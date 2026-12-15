import DietApplication
import DietDomain
import SwiftUI

/// Um alimento que não está na lista, com os números do rótulo.
struct NewFoodView: View {
    @State var form: FoodForm
    let onAdd: (FoodPortion, Barcode?) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                field("Nome", "Pão de queijo", text: $form.name)
                field("Quantidade", "1 unidade, 30 g…", text: Binding { form.amount } set: { form.write(amount: $0) })
                HStack(spacing: 12) {
                    field("Calorias", "120", text: Binding { form.kcal } set: { form.write(kcal: $0) }, isNumber: true)
                    field("Proteína (g)", "3", text: Binding { form.protein } set: { form.write(protein: $0) }, isNumber: true)
                }
                HStack(spacing: 12) {
                    field("Carboidrato (g)", "20", text: Binding { form.carbs } set: { form.write(carbs: $0) }, isNumber: true)
                    field("Gordura (g)", "5", text: Binding { form.fat } set: { form.write(fat: $0) }, isNumber: true)
                }
                Text(form.hint).font(.footnote).foregroundStyle(.muted)
                Button("Adicionar") { if let food = form.food { onAdd(food, form.code) } }
                    .display(.title3)
                    .buttonStyle(.pill(.filled))
                    .disabled(form.food == nil)
                    .opacity(form.food == nil ? 0.4 : 1)
            }
            .padding(20)
        }
        .background(.white)
        .foregroundStyle(.ink)
        .navigationTitle(form.code == nil ? "Novo alimento" : "Confira o alimento")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func field(_ title: String, _ prompt: String, text: Binding<String>, isNumber: Bool = false) -> some View {
        LabeledField(title: title, prompt: prompt, text: text).keyboardType(isNumber ? .decimalPad : .default)
    }
}
