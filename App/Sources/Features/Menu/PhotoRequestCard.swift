import DietDomain
import DietExchange
import SwiftUI

/// Os pratos sem foto e o pedido para uma IA criar as imagens.
struct PhotoRequestCard: View {
    let dishes: [MealOption]
    @State private var isCopied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(dishes.count == 1 ? "1 prato sem foto" : "\(dishes.count) pratos sem foto").display(.headline)
            Text("Copie o pedido, cole na sua IA e salve as imagens. Depois toque em Adicionar foto em cada prato.")
                .font(.subheadline)
                .foregroundStyle(.muted)
            Button(isCopied ? "Pedido copiado" : "Copiar pedido de fotos") {
                UIPasteboard.general.string = AIRequest.photos(of: dishes)
                isCopied = true
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.pill(.soft, height: 44))
        }
        .padding(18)
        .background(.white, in: .rect(cornerRadius: 24))
    }
}
