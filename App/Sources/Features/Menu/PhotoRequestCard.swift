import DietDomain
import DietExchange
import PhotosUI
import SwiftUI

/// Os pratos sem foto: o pedido de uma imagem para a IA e a volta dela, que o app separa prato a prato.
struct PhotoRequestCard: View {
    let missing: [MealOption]
    /// A imagem escolhida e o prato de cada célula. `nil` é um prato que já ganhou outra foto: a célula dele fica de fora.
    let onPick: (Data?, [MealOption?]) -> Void

    /// O último pedido copiado. Fica guardado porque a imagem pode voltar depois de o app ser fechado.
    @AppStorage("pratosDoPedidoDeFotos") private var requested = ""
    @State private var copied: [String] = []
    @State private var pickedItem: PhotosPickerItem?

    private var batch: [MealOption] { Array(missing.prefix(PhotoGrid.capacity)) }

    /// Os pratos do último pedido, enquanto algum deles ainda estiver sem foto.
    private var expected: [MealOption?] {
        let dishes = requested.split(separator: "\n").map { slug in missing.first { $0.slug == slug } }
        return dishes.contains { $0 != nil } ? dishes : batch
    }

    var body: some View {
        let isCopied = !copied.isEmpty && copied == batch.map(\.slug)
        VStack(alignment: .leading, spacing: 10) {
            Text(missing.count == 1 ? "1 prato sem foto" : "\(missing.count) pratos sem foto").display(.headline)
            Text(explanation).font(.subheadline).foregroundStyle(.muted).fixedSize(horizontal: false, vertical: true)
            Button(isCopied ? "Pedido copiado" : copyTitle) {
                UIPasteboard.general.string = AIRequest.photos(of: batch)
                copied = batch.map(\.slug)
                requested = copied.joined(separator: "\n")
            }
            .buttonStyle(.pill(isCopied ? .soft : .filled, height: 48))
            PhotosPicker(selection: $pickedItem, matching: .images) { Text("Adicionar a imagem pronta") }
                .buttonStyle(.pill(isCopied ? .filled : .soft, height: 48))
        }
        .font(.subheadline.weight(.semibold))
        .padding(18)
        .background(.white, in: .rect(cornerRadius: 24))
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            pickedItem = nil
            let dishes = expected
            Task { onPick(try? await item.loadTransferable(type: Data.self), dishes) }
        }
    }

    private var copyTitle: String {
        missing.count > batch.count ? "Copiar pedido de \(batch.count) fotos" : "Copiar pedido"
    }

    private var explanation: String {
        switch missing.count {
        case 1: "Cole o pedido na sua IA, salve a imagem e adicione aqui."
        case ...PhotoGrid.capacity:
            "Cole o pedido na sua IA. Ela cria uma imagem com todos, e o app separa as fotos."
        default:
            "Cole o pedido na sua IA. Ela cria uma imagem com \(batch.count) pratos, e o app separa as fotos. Depois é só repetir com os outros."
        }
    }
}
