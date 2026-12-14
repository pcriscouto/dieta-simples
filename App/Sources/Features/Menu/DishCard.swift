import DietApplication
import DietDomain
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Um prato do cardápio. Cuida também da foto dele: escolher, colar, encaixar e remover.
struct DishCard: View {
    @Environment(PhotoLibrary.self) private var photos
    @State private var isPickingPhoto = false
    @State private var pickedItem: PhotosPickerItem?
    @State private var draft: PhotoDraft?
    @State private var isUnreadable = false
    let dish: MealOption
    let isOn: Bool
    let onPick: () -> Void
    let onEdit: () -> Void

    private let shape = RoundedRectangle(cornerRadius: 26)

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onPick) {
                VStack(spacing: 6) {
                    Plate(dish: dish).padding(.horizontal, 6)
                    Text(dish.name).font(.subheadline.weight(.semibold))
                    Text("\(Format.number(dish.kcal)) kcal").font(.footnote).foregroundStyle(.muted)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isOn ? .isSelected : [])
            if photos.image(of: dish) == nil {
                Button("Adicionar foto") { isPickingPhoto = true }
                    .font(.footnote.weight(.semibold))
                    .frame(minHeight: 44)
            }
        }
        .padding(12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(isOn ? .white : .soft, in: shape)
        .overlay { if isOn { shape.strokeBorder(.leaf, lineWidth: 2.5) } }
        .contentShape(.contextMenuPreview, shape)
        .contextMenu {
            Button("Editar prato", systemImage: "pencil", action: onEdit)
            Button("Escolher foto", systemImage: "photo") { isPickingPhoto = true }
            Button("Colar foto", systemImage: "doc.on.clipboard") {
                let content = UIPasteboard.general.photo
                Task { await frame(content) }
            }
            if photos.url(of: dish) != nil {
                Button("Remover foto", systemImage: "trash", role: .destructive) { photos.remove(dish) }
            }
        }
        .photosPicker(isPresented: $isPickingPhoto, selection: $pickedItem, matching: .images)
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            pickedItem = nil
            Task { await frame(try? await item.loadTransferable(type: Data.self)) }
        }
        .fullScreenCover(item: $draft) { draft in
            PhotoFramingView(dish: dish.name, image: draft.image) { crop async throws(PhotoLibrary.Failure) in
                try await photos.set(draft.content, crop: crop, for: dish)
            }
        }
        .alert("Não consegui usar essa foto", isPresented: $isUnreadable) {
        } message: {
            Text("Tente outra imagem.")
        }
    }

    /// Abre a imagem para a pessoa encaixar o prato no círculo.
    private func frame(_ content: Data?) async {
        draft = await PhotoDraft(content)
        isUnreadable = draft == nil
    }
}

extension UIPasteboard {
    /// O arquivo como foi copiado; só converte quando não há um formato pronto.
    fileprivate var photo: Data? {
        data(forPasteboardType: UTType.png.identifier) ?? data(forPasteboardType: UTType.jpeg.identifier)
            ?? image?.jpegData(compressionQuality: 0.95)
    }
}
