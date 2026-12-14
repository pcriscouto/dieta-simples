import DietApplication
import DietDomain
import DietExchange
import PhotosUI
import SwiftUI

/// Os pratos sem foto: o pedido de uma imagem para a IA e a volta dela, que o app separa prato a prato.
struct PhotoRequestSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(PhotoLibrary.self) private var photos
    @Environment(\.dismiss) private var dismiss

    /// O último pedido copiado. Fica guardado porque a imagem pode voltar depois de o app ser fechado.
    @AppStorage("pratosDoPedidoDeFotos") private var requested = ""
    @State private var copied: String?
    @State private var pickedItem: PhotosPickerItem?
    /// A imagem escolhida e o prato de cada célula.
    @State private var review: (draft: PhotoDraft, dishes: [MealOption?])?
    @State private var isUnreadable = false

    private var missing: [MealOption] { model.diet?.dishes.filter { photos.image(of: $0) == nil } ?? [] }

    var body: some View {
        let request = PhotoRequest(missing: missing)
        let isCopied = copied == request.key
        FittedSheet {
            VStack(alignment: .leading, spacing: 10) {
                Text(request.title).display(.title2).accessibilityAddTraits(.isHeader)
                Text(request.explanation).font(.body).foregroundStyle(.muted).fixedSize(horizontal: false, vertical: true).padding(.bottom, 8)
                Button(isCopied ? "Pedido copiado" : request.copyTitle) {
                    UIPasteboard.general.string = AIRequest.photos(of: request.batch)
                    copied = request.key
                    requested = request.key
                }
                .buttonStyle(.pill(isCopied ? .soft : .filled))
                PhotosPicker(selection: $pickedItem, matching: .images) { Text("Adicionar a imagem pronta") }
                    .buttonStyle(.pill(isCopied ? .filled : .soft))
            }
            .font(.body.weight(.semibold))
        }
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            pickedItem = nil
            let dishes = request.expected(from: requested)
            Task {
                let content = try? await item.loadTransferable(type: Data.self)
                if let draft = await PhotoDraft(content) { review = (draft, dishes) } else { isUnreadable = true }
            }
        }
        .fullScreenCover(isPresented: Binding { review != nil } set: { if !$0 { review = nil } }) {
            // Com todos os pratos prontos, não há mais o que pedir.
            if missing.isEmpty { dismiss() }
        } content: {
            if let review {
                PhotoSheetView(image: review.draft.image, dishes: review.dishes) { crops async throws(PhotoLibrary.Failure) in
                    try await photos.set(review.draft.content, crops: crops)
                }
            }
        }
        .alert("Não consegui usar essa imagem", isPresented: $isUnreadable) {
        } message: {
            Text("Tente outra imagem.")
        }
    }
}
