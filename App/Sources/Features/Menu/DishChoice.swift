import DietApplication
import DietDomain
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Um prato de uma refeição; o escolhido mostra os alimentos. Cuida também da foto dele: escolher, colar, encaixar e remover.
struct DishChoice: View {
    @Environment(PhotoLibrary.self) private var photos
    @State private var isPickingPhoto = false
    @State private var pickedItem: PhotosPickerItem?
    @State private var draft: PhotoDraft?
    @State private var isUnreadable = false
    let dish: MealOption
    let symbol: String
    /// `nil` quando é o único prato: não há o que escolher.
    let isOn: Bool?
    let onPick: () -> Void
    let onEdit: () -> Void

    private let shape = RoundedRectangle(cornerRadius: 24)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 4) {
                if let isOn {
                    Button(action: onPick) { title }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                } else {
                    title.accessibilityElement(children: .combine)
                }
                options
            }
            if isOn != false { foods }
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 10)
        .background(.ground, in: shape)
        .overlay { if isOn == true { shape.strokeBorder(.leaf, lineWidth: 2.5) } }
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

    private var title: some View {
        HStack(spacing: 14) {
            Plate(dish: dish, symbol: symbol).frame(width: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(dish.name).font(.body.weight(.semibold))
                Text("\(Format.number(dish.kcal)) kcal").font(.subheadline.weight(.semibold)).foregroundStyle(.leaf)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .contentShape(.rect)
    }

    private var foods: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(dish.items.enumerated()), id: \.offset) { _, item in
                Text("\(Text(item.line.amount).fontWeight(.semibold).foregroundStyle(.ink)) \(item.line.food)")
            }
            MacroRow(macros: dish.macros).padding(.top, 6)
        }
        .font(.subheadline)
        .foregroundStyle(.muted)
        .padding(.horizontal, 6)
        .padding(.bottom, 6)
    }

    private var options: some View {
        Menu {
            Button("Editar prato", systemImage: "pencil", action: onEdit)
            Button("Escolher foto", systemImage: "photo") { isPickingPhoto = true }
            Button("Colar foto", systemImage: "doc.on.clipboard") {
                let content = UIPasteboard.general.photo
                Task { await frame(content) }
            }
            if photos.url(of: dish) != nil {
                Button("Remover foto", systemImage: "trash", role: .destructive) { photos.remove(dish) }
            }
        } label: {
            Image(systemName: "ellipsis").font(.headline).foregroundStyle(.ink).frame(width: 44, height: 44).contentShape(.rect)
        }
        .accessibilityLabel("Mais opções de \(dish.name)")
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
