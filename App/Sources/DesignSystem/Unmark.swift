import SwiftUI

/// Desmarcar apaga um registro, e um toque sem querer passaria despercebido. Espera a pessoa confirmar.
struct Unmark {
    let name: String
    let action: () -> Void
}

extension View {
    func confirmUnmark(_ pending: Binding<Unmark?>) -> some View {
        alert(
            "Desmarcar \(pending.wrappedValue?.name ?? "")?",
            isPresented: Binding { pending.wrappedValue != nil } set: { if !$0 { pending.wrappedValue = nil } },
            presenting: pending.wrappedValue
        ) { item in
            Button("Desmarcar", role: .destructive) { withAnimation(.snappy, item.action) }
            Button("Manter", role: .cancel) {}
        } message: { _ in
            Text("O registro será apagado.")
        }
    }
}
