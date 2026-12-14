import DietDomain
import SwiftUI

/// Uma troca de cardápio que deixaria marcas do dia sem lugar. Espera a pessoa confirmar.
struct PendingSwitch: Identifiable {
    let plan: DayPlan
    let lost: [String]
    var id: String { plan.id }
}

extension View {
    /// Pergunta antes de trocar, dizendo o que deixa de aparecer.
    func confirmSwitch(_ pending: Binding<PendingSwitch?>, onConfirm: @escaping (DayPlan) -> Void) -> some View {
        alert(
            "Trocar para \(pending.wrappedValue?.plan.name ?? "")?",
            isPresented: Binding { pending.wrappedValue != nil } set: { if !$0 { pending.wrappedValue = nil } },
            presenting: pending.wrappedValue
        ) { item in
            Button("Trocar mesmo assim") { onConfirm(item.plan) }
            Button("Cancelar", role: .cancel) {}
        } message: { item in
            Text(
                "Este cardápio não tem \(item.lost.joinedInPortuguese), que você já marcou. A marca fica guardada e volta se você trocar de novo."
            )
        }
    }
}
