import DietApplication
import DietDomain
import DietExchange
import SwiftUI

/// Registra outra coisa no lugar do prato da dieta: um toque num prato conhecido ou escrever o que foi.
struct OtherMealView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var kcal = ""
    @State private var size = Size.same
    @State private var dish = DishDraft()
    @State private var isBuilding = false
    @State private var known: [MealOption] = []
    @State private var foods: [FoodPortion] = []
    let entry: DayOverview.MealEntry
    let onEat: (MealOption) -> Void

    /// O tamanho em relação ao prato da dieta: quem come fora raramente sabe as calorias.
    private enum Size: String, CaseIterable {
        case less = "Menos"
        case same = "Parecido"
        case more = "Mais"

        func kcal(planned: Int) -> Int {
            let factor = switch self { case .less: 0.5; case .same: 1.0; case .more: 1.5 }
            return Int((Double(max(planned, 100)) * factor / 10).rounded()) * 10
        }
    }

    private var name: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var total: Int { Int(kcal) ?? size.kcal(planned: entry.option.kcal) }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !name.isEmpty { written.padding(.bottom, 20) }
                    let dishes = suggestions
                    if !dishes.isEmpty {
                        Text(name.isEmpty ? "Um toque já registra" : "Ou escolha um destes")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.muted)
                            .padding(.vertical, 8)
                    }
                    ForEach(dishes, id: \.slug) { dish in
                        Button { finish(dish) } label: { DishRow(dish: dish, showsAmount: true) }.buttonStyle(.plain)
                        Hairline()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(.white)
            .foregroundStyle(.ink)
            .navigationTitle("O que você comeu?")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top, spacing: 0) { searchBar }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar", systemImage: "xmark") { dismiss() } }
            }
            .navigationDestination(isPresented: $isBuilding) {
                DishEditorView(dish: $dish).toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Registrar") { if let option = dish.option { finish(option) } }
                            .fontWeight(.semibold)
                            .buttonStyle(.glassProminent)
                            .disabled(dish.option == nil)
                    }
                }
            }
        }
        .tint(.leaf)
        .onAppear {
            guard known.isEmpty else { return }
            var seen: Set = [entry.option.slug]
            known = (model.diary.otherDishes() + (model.diet?.dishes ?? [])).filter { seen.insert($0.slug).inserted }
            foods = FoodCatalog.foods(of: model.diet)
        }
    }

    private var searchBar: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("O que você comeu", text: $text, prompt: Text("Escreva: pizza, sanduíche…"))
                .submitLabel(.done)
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
                .background(.soft, in: .capsule)
            Button {
                if dish.isBlank { dish.name = name }
                isBuilding = true
            } label: {
                Label("Montar com alimentos", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.leaf)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .background(.white)
    }

    /// O que foi escrito, com as calorias por comparação ou pelo número.
    private var written: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Comparado a \(entry.option.name)").font(.subheadline.weight(.semibold))
            HStack(spacing: 4) {
                ForEach(Size.allCases, id: \.self) { item in
                    let isOn = item == size && kcal.isEmpty
                    Button(item.rawValue) {
                        size = item
                        kcal = ""
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.pill(isOn ? .filled : .plain, height: 46))
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(4)
            .background(.white, in: .capsule)
            HStack {
                Text("Ou, se souber, as calorias").font(.subheadline)
                Spacer(minLength: 8)
                TextField("Calorias", text: $kcal, prompt: Text("\(size.kcal(planned: entry.option.kcal))"))
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .display(.title3)
                    .frame(width: 92, height: 44)
                    .background(.white, in: .rect(cornerRadius: 14))
                    .onChange(of: kcal) { _, new in
                        let digits = String(new.filter { "0"..."9" ~= $0 }.prefix(4))
                        if digits != new { kcal = digits }
                    }
            }
            Button("Comi, \(Format.number(total)) kcal") {
                let title = name.uppercasedFirst
                finish(MealOption(name: title, items: [FoodPortion(name: title, amount: Amount("1 porção"), kcal: Double(total), proteinG: 0)]))
            }
            .display(.title3)
            .buttonStyle(.pill(.filled))
        }
        .padding(16)
        .background(.ground, in: .rect(cornerRadius: 22))
    }

    /// Sem busca, os pratos conhecidos. Com busca, também os alimentos soltos, como uma banana.
    private var suggestions: [MealOption] {
        guard !name.isEmpty else { return known }
        let dishes = known.filter { $0.name.matches(search: name) }
        let names = Set(dishes.map(\.slug))
        return dishes
            + FoodCatalog.search(name, in: foods).filter { !names.contains($0.name.slug) }.prefix(8)
            .map { MealOption(name: $0.name, items: [$0]) }
    }

    private func finish(_ dish: MealOption) {
        onEat(dish)
        dismiss()
    }
}
