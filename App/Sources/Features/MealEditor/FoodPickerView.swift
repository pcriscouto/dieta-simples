import DietApplication
import DietDomain
import DietExchange
import SwiftUI

/// Busca e marca vários alimentos de uma vez. Cada toque já entra no prato.
struct FoodPickerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var own: [FoodPortion] = []
    @State private var isCreating = false
    @Binding var dish: DishDraft

    private var cleanSearch: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let foods = FoodCatalog.search(search, in: own)
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if cleanSearch.isEmpty, !own.isEmpty {
                        Text("Da sua dieta").font(.subheadline.weight(.semibold)).foregroundStyle(.muted).padding(.vertical, 8)
                    }
                    ForEach(foods, id: \.name) { food in
                        row(food)
                        Hairline()
                    }
                    Button { isCreating = true } label: {
                        Label(cleanSearch.isEmpty ? "Criar alimento" : "Criar “\(cleanSearch)”", systemImage: "plus")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.leaf)
                            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    if !cleanSearch.isEmpty {
                        Text("Calorias estimadas pela tabela USDA ou pela sua dieta.")
                            .font(.footnote)
                            .foregroundStyle(.muted)
                            .padding(.vertical, 8)
                    }
                }
                .padding(.horizontal, 20)
            }
            .scrollDismissesKeyboard(.immediately)
            .background(.white)
            .foregroundStyle(.ink)
            .navigationTitle("Alimentos")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top, spacing: 0) { searchBar }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Pronto") { dismiss() }.fontWeight(.semibold).buttonStyle(.glassProminent)
                }
            }
            .navigationDestination(isPresented: $isCreating) {
                NewFoodView(name: cleanSearch) { food in
                    add(food)
                    isCreating = false
                }
            }
        }
        .tint(.leaf)
        .onAppear { if own.isEmpty { own = FoodCatalog.foods(of: model.diet) } }
    }

    /// Fica sempre à vista, com o que já entrou no prato.
    private var searchBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(.muted).accessibilityHidden(true)
                TextField("Buscar alimento", text: $search, prompt: Text("Buscar arroz, ovo, queijo…"))
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                if !search.isEmpty {
                    Button("Limpar busca", systemImage: "xmark.circle.fill") { search = "" }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.muted)
                        .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .background(.soft, in: .capsule)
            if !dish.foods.isEmpty {
                Text("No prato: \(dish.foods.map(\.portion.name.lowercasedFirst).joinedInPortuguese)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.leaf)
                    .lineLimit(2)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(.white)
    }

    private func row(_ food: FoodPortion) -> some View {
        let isOn = dish.contains(food.name)
        return Button {
            if isOn { dish.foods.removeAll { $0.portion.name.slug == food.name.slug } } else { add(food) }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(food.name).font(.body.weight(.semibold))
                    Text("\(food.amount), \(Format.number(food.kcal.rounded())) kcal").font(.subheadline).foregroundStyle(.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                CheckMark(isOn: isOn)
            }
            .padding(.vertical, 10)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isOn)
    }

    private func add(_ food: FoodPortion) {
        dish.foods.append(.init(food))
        search = ""
    }
}

/// Um alimento que não está na lista, com os números do rótulo.
private struct NewFoodView: View {
    @State var name: String
    @State private var amount = ""
    @State private var kcal = ""
    @State private var protein = ""
    let onAdd: (FoodPortion) -> Void

    /// `nil` enquanto faltar o nome ou as calorias.
    private var food: FoodPortion? {
        let clean = { (text: String) in text.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard !clean(name).isEmpty, let calories = number(kcal) else { return nil }
        let written = clean(amount).isEmpty ? "porção" : clean(amount)
        let portion = FoodPortion(
            name: clean(name), amount: written, kcal: calories, proteinG: number(protein) ?? 0)
        guard let quantity = portion.quantity else {
            return FoodPortion(name: portion.name, amount: "1 \(written)", kcal: calories, proteinG: portion.proteinG)
        }
        return quantity > 0 ? portion : nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                field("Nome", "Pão de queijo", text: $name)
                field("Quantidade", "1 unidade, 30 g…", text: $amount)
                HStack(spacing: 12) {
                    field("Calorias", "120", text: $kcal, isNumber: true)
                    field("Proteína (g)", "3", text: $protein, isNumber: true)
                }
                Text("Use os números do rótulo para essa quantidade.").font(.footnote).foregroundStyle(.muted)
                Button("Adicionar") { if let food { onAdd(food) } }
                    .display(.title3)
                    .buttonStyle(.pill(.filled))
                    .disabled(food == nil)
                    .opacity(food == nil ? 0.4 : 1)
            }
            .padding(20)
        }
        .background(.white)
        .foregroundStyle(.ink)
        .navigationTitle("Novo alimento")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func number(_ text: String) -> Double? {
        Double(text.replacing(",", with: ".").trimmingCharacters(in: .whitespaces)).flatMap { $0 >= 0 && $0.isFinite ? $0 : nil }
    }

    private func field(_ title: String, _ prompt: String, text: Binding<String>, isNumber: Bool = false) -> some View {
        LabeledField(title: title, prompt: prompt, text: text).keyboardType(isNumber ? .decimalPad : .default)
    }
}
