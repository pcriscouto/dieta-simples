import DietApplication
import DietDomain
import SwiftUI

/// Depois de um prato novo entrar pela Conversa: a foto sai dali mesmo, sem ir ao fim do Plano.
struct PhotoOffer: View {
    @Environment(PhotoLibrary.self) private var photos
    @Environment(\.supportsImagePlayground) private var hasImagePlayground
    let dishes: [MealOption]
    /// Os pratos da folha aberta. Ficam fixos para a folha não fechar quando a foto chega.
    @State private var creating: [MealOption] = []

    private var missing: [MealOption] {
        dishes.filter { photos.image(of: $0) == nil && $0.imageURL == nil }
    }

    var body: some View {
        let missing = missing
        VStack {
            if !missing.isEmpty {
                Button { creating = missing } label: {
                    Label(missing.count == 1 ? "Criar a foto" : "Criar as \(missing.count) fotos", systemImage: "sparkles")
                }
                .font(.body.weight(.semibold))
                .buttonStyle(.pill(.soft, height: 48))
            }
        }
        .sheet(isPresented: Binding { !creating.isEmpty } set: { if !$0 { creating = [] } }) {
            PhotoRequestSheet(dishes: creating, startsAtOnce: hasImagePlayground)
        }
    }
}
