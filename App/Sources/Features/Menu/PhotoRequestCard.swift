import DietApplication
import DietDomain
import DietExchange
import PhotosUI
import SwiftUI

/// Os pratos sem foto: o pedido de uma imagem para a IA e a volta dela, que o app separa prato a prato.
struct PhotoRequestCard: View {
    let request: PhotoRequest
    /// A imagem escolhida e o prato de cada célula.
    let onPick: (Data?, [MealOption?]) -> Void

    /// O último pedido copiado. Fica guardado porque a imagem pode voltar depois de o app ser fechado.
    @AppStorage("pratosDoPedidoDeFotos") private var requested = ""
    @State private var copied: String?
    @State private var pickedItem: PhotosPickerItem?

    var body: some View {
        let isCopied = copied == request.key
        VStack(alignment: .leading, spacing: 10) {
            Text(request.title).display(.headline)
            Text(request.explanation).font(.subheadline).foregroundStyle(.muted).fixedSize(horizontal: false, vertical: true)
            Button(isCopied ? "Pedido copiado" : request.copyTitle) {
                UIPasteboard.general.string = AIRequest.photos(of: request.batch)
                copied = request.key
                requested = request.key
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
            let dishes = request.expected(from: requested)
            Task { onPick(try? await item.loadTransferable(type: Data.self), dishes) }
        }
    }
}
