import DietDomain
import SwiftUI

/// O que dá para fazer com uma comida fora do plano já registrada.
struct ExtraActions {
    /// Hoje, até agora; num dia que passou, até a meia-noite.
    let latest: Int
    let onChange: (Extra) -> Void
    /// Um prato com vários alimentos se ajusta numa folha.
    let onAdjust: (Extra) -> Void
    let onRemove: (Extra) -> Void
}

/// O iogurte que entrou no almoço: um toque abre a hora, a quantidade e "Tirar do dia".
struct ExtraRow: View {
    let extra: Extra
    let isOpen: Bool
    let actions: ExtraActions
    let onOpen: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onOpen) {
                HStack(spacing: 10) {
                    Plate(dish: extra.dish, symbol: MealSymbol.at(extra.minutes)).frame(width: 44)
                    Text(extra.dish.name).font(.callout.weight(.semibold)).lineLimit(1)
                    Spacer(minLength: 4)
                    Text("\(Format.time(extra.minutes)) · \(Format.number(extra.kcal)) kcal")
                        .font(.subheadline)
                        .monospacedDigit()
                        .foregroundStyle(.muted)
                        .lineLimit(1)
                        .layoutPriority(1)
                }
                .padding(.leading, 6)
                .padding(.trailing, 16)
                .frame(minHeight: 56)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(extra.dish.name), \(Format.time(extra.minutes)), \(Format.number(extra.kcal)) kcal")
            .accessibilityHint(isOpen ? "Fecha os ajustes" : "Ajusta ou tira do dia")
            if isOpen {
                ExtraControls(extra: extra, background: .white, actions: actions).padding(.horizontal, 6)
                Button("Tirar do dia") { actions.onRemove(extra) }
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.muted)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .contentShape(.rect)
                    .buttonStyle(.plain)
            }
        }
        .background(.ground, in: .rect(cornerRadius: 28))
        .id(extra.id)
    }
}

/// A hora e a quantidade, lado a lado.
struct ExtraControls: View {
    let extra: Extra
    let background: Color
    let actions: ExtraActions

    var body: some View {
        HStack(spacing: 8) {
            TimePicker(minutes: extra.minutes, latest: actions.latest) { minutes in
                var new = extra
                new.minutes = minutes
                actions.onChange(new)
            }
            .fixedSize()
            .frame(minHeight: 48)
            .padding(.horizontal, 6)
            if let item = extra.dish.items.first, extra.stepped(up: true) != nil {
                HStack(spacing: 0) {
                    step("minus", "Diminuir", up: false)
                    Text(item.amount.text)
                        .display(.headline)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity)
                        .contentTransition(.numericText())
                    step("plus", "Aumentar", up: true)
                }
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(background, in: .capsule)
            } else {
                Button { actions.onAdjust(extra) } label: {
                    Label("Ajustar", systemImage: "pencil")
                        .font(.callout.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(background, in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func step(_ symbol: String, _ label: String, up: Bool) -> some View {
        let next = extra.stepped(up: up)
        return Button { if let next { withAnimation(.snappy) { actions.onChange(next) } } } label: {
            Image(systemName: symbol).font(.body.weight(.bold)).foregroundStyle(.leaf).frame(width: 46, height: 48).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .disabled(next == extra)
        .opacity(next == extra ? 0.4 : 1)
        .accessibilityLabel("\(label) \(extra.dish.name)")
        .accessibilityValue(extra.dish.items.first?.amount.text ?? "")
    }
}

/// Os alimentos de uma comida fora do plano, para corrigir.
struct AdjustExtraView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var dish: DishDraft
    let extra: Extra
    let onSave: (Extra) -> Void

    init(extra: Extra, onSave: @escaping (Extra) -> Void) {
        (self.extra, self.onSave) = (extra, onSave)
        _dish = State(initialValue: DishDraft(extra.dish))
    }

    var body: some View {
        NavigationStack {
            DishEditorView(dish: $dish).toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar", systemImage: "xmark") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salvar") {
                        guard let option = dish.option else { return }
                        var new = extra
                        new.dish = option
                        onSave(new)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .buttonStyle(.glassProminent)
                    .disabled(dish.option == nil)
                }
            }
        }
        .tint(.leaf)
    }
}
