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
    @State private var isScanning = false
    @Binding var dish: DishDraft

    private var cleanSearch: String { search.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        let foods = FoodCatalog.search(search, in: own)
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if cleanSearch.isEmpty, !own.isEmpty {
                        Text("Seus alimentos").font(.subheadline.weight(.semibold)).foregroundStyle(.muted).padding(.vertical, 8)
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
                NewFoodView(form: FoodForm(name: cleanSearch), onAdd: create)
            }
            .navigationDestination(isPresented: $isScanning) { BarcodeFoodView(onAdd: create) }
        }
        .tint(.leaf)
        .onChange(of: model.diary.createdFoods, initial: true) { _, created in
            own = FoodCatalog.foods(of: model.diet, created: created)
        }
    }

    /// Fica sempre à vista, com o que já entrou no prato.
    private var searchBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                searchField
                Button("Ler código de barras", systemImage: "barcode.viewfinder") { isScanning = true }
                    .labelStyle(.iconOnly)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.leaf)
                    .frame(width: 48, height: 48)
                    .background(.soft, in: .circle)
                    .contentShape(.circle)
                    .buttonStyle(.plain)
            }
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

    private var searchField: some View {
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
    }

    private func row(_ food: FoodPortion) -> some View {
        let isOn = dish.contains(food.name)
        return Button {
            if isOn { dish.foods.removeAll { $0.portion.name.slug == food.name.slug } } else { add(food) }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(food.name).font(.body.weight(.semibold))
                    Text("\(food.amount.text), \(Format.number(food.kcal.rounded())) kcal").font(.subheadline).foregroundStyle(.muted)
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
        .contextMenu {
            if model.diary.createdFoods.contains(where: { $0.food.name.slug == food.name.slug }) {
                Button("Tirar dos seus alimentos", systemImage: "trash", role: .destructive) {
                    model.edit("Tirou um alimento criado") { diary, _ in diary.forgetFood(named: food.name) }
                }
            }
        }
    }

    /// Fica guardado para a próxima busca ou leitura do código.
    private func create(_ food: FoodPortion, code: Barcode?) {
        model.edit("Criou um alimento") { diary, _ in diary.remember(food, code: code) }
        // Lido de novo, vale o que acabou de ser conferido.
        dish.foods.removeAll { $0.portion.name.slug == food.name.slug }
        add(food)
        isCreating = false
        isScanning = false
    }

    private func add(_ food: FoodPortion) {
        dish.foods.append(.init(food))
        search = ""
    }
}
