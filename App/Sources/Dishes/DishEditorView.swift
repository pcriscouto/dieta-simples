import DietApplication
import DietDomain
import DietExchange
import SwiftUI

/// O nome e os alimentos de um prato.
struct DishEditorView: View {
    @State private var isAddingFood: Bool
    @FocusState private var isTyping: Bool
    @Binding var dish: DishDraft
    /// `nil` quando o prato não é de uma refeição da dieta.
    let onRemove: (() -> Void)?

    init(dish: Binding<DishDraft>, onRemove: (() -> Void)? = nil) {
        _dish = dish
        self.onRemove = onRemove
        // Um prato novo começa pelos alimentos: o nome sai deles.
        _isAddingFood = State(initialValue: dish.wrappedValue.foods.isEmpty)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 16) {
                    Plate(dish: dish.original ?? MealOption(name: dish.title, items: [])).frame(width: 84)
                    VStack(alignment: .leading, spacing: 4) {
                        TextField("Nome do prato", text: $dish.name, prompt: Text(""), axis: .vertical)
                            .display(.title2)
                            .focused($isTyping)
                            .submitLabel(.done)
                            .onChange(of: dish.name) { _, name in
                                // Num campo de várias linhas, "OK" escreve uma quebra de linha.
                                guard name.contains("\n") else { return }
                                dish.name = name.replacing("\n", with: "")
                                isTyping = false
                            }
                            .background(alignment: .topLeading) {
                                // O nome sugerido, que o próprio campo cortaria numa linha só.
                                if dish.name.isEmpty { Text(dish.title).display(.title2).lineLimit(1).minimumScaleFactor(0.6) }
                            }
                        Text(total).font(.subheadline).foregroundStyle(.muted).contentTransition(.numericText())
                    }
                    PencilMark()
                }
                VStack(spacing: 0) {
                    ForEach($dish.foods) { $food in
                        FoodLine(portion: $food.portion) { withAnimation { dish.foods.removeAll { $0.id == food.id } } }
                        Hairline()
                    }
                    Button { isAddingFood = true } label: {
                        Label("Adicionar alimento", systemImage: "plus")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.leaf)
                            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 16)
                .background(.white, in: .rect(cornerRadius: 22))
                if let onRemove {
                    Button("Tirar este prato da refeição", role: .destructive, action: onRemove)
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.red)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.ground)
        .foregroundStyle(.ink)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isAddingFood) { FoodPickerView(dish: $dish) }
    }

    private var total: String {
        guard let option = dish.option else { return "Sem alimentos" }
        return "\(Format.number(option.kcal)) kcal, \(option.proteinG) g de proteína"
    }
}

/// Um alimento do prato: − e + para ajustar, ou um toque no número para escrever.
private struct FoodLine: View {
    @FocusState private var isTyping: Bool
    @State private var text = ""
    @Binding var portion: FoodPortion
    let onRemove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(portion.name).font(.body.weight(.semibold))
                    Text("\(Format.number(portion.kcal.rounded())) kcal").font(.subheadline).foregroundStyle(.muted)
                }
                Spacer(minLength: 8)
                Button("Tirar \(portion.name)", systemImage: "xmark", action: onRemove)
                    .labelStyle(.iconOnly)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.muted)
                    .frame(width: 44, height: 44, alignment: .trailing)
                    .contentShape(.rect)
                    .buttonStyle(.plain)
            }
            if portion.amount.quantity == nil {
                Text(portion.amount.text)
            } else {
                HStack(spacing: 8) {
                    step("minus", "Diminuir \(portion.name)", up: false)
                    TextField("Quantidade de \(portion.name)", text: $text)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.center)
                        .display(.title3)
                        .focused($isTyping)
                        .frame(width: 76, height: 44)
                        .background(.ground, in: .rect(cornerRadius: 14))
                    step("plus", "Aumentar \(portion.name)", up: true)
                    unit.padding(.leading, 4)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.vertical, 12)
        .onAppear(perform: show)
        .onChange(of: portion.amount.quantity) { if !isTyping { show() } }
        .onChange(of: text) { _, text in
            guard isTyping, let quantity = number(in: text), quantity > 0, quantity <= 10_000 else { return }
            portion = portion.with(quantity: quantity)
        }
        .onChange(of: isTyping) { _, isTyping in if isTyping { text = "" } else { show() } }
        .toolbar {
            if isTyping {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("OK") { isTyping = false }.fontWeight(.semibold)
                }
            }
        }
    }

    /// Com duas medidas, um toque troca "2 ovos" por "100 g".
    @ViewBuilder private var unit: some View {
        if let other = FoodCatalog.otherMeasure(of: portion) {
            Button {
                isTyping = false
                portion = other
                show()
            } label: {
                HStack(spacing: 4) {
                    Text(portion.amount.unitText).multilineTextAlignment(.leading)
                    Image(systemName: "arrow.left.arrow.right").font(.caption.weight(.semibold))
                }
                .foregroundStyle(.leaf)
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(portion.amount.unitText). Trocar para \(other.amount.text)")
        } else {
            Text(portion.amount.unitText)
        }
    }

    private func step(_ symbol: String, _ label: String, up: Bool) -> some View {
        let next = portion.stepped(up: up)
        return Button {
            isTyping = false
            portion = next
        } label: {
            Image(systemName: symbol).font(.body.weight(.semibold)).frame(width: 44, height: 44).background(.soft, in: .circle)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .disabled(next == portion)
        .opacity(next == portion ? 0.4 : 1)
        .accessibilityLabel(label)
        .accessibilityValue(portion.amount.text)
    }

    private func show() { text = portion.amount.quantity.map(Format.number) ?? "" }
    private func number(in text: String) -> Double? { Double(text.replacing(",", with: ".")) }
}
