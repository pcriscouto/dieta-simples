import DietApplication
import DietDomain
import PhotosUI
import SwiftUI

/// Um prato do cardápio. Cuida também da foto dele: escolher, colar e remover.
struct DishCard: View {
    @Environment(PhotoLibrary.self) private var photos
    @State private var isPickingPhoto = false
    @State private var pickedItem: PhotosPickerItem?
    @State private var photoProblem: PhotoLibrary.Failure?
    let dish: MealOption
    let isOn: Bool
    let onPick: () -> Void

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
            Button("Escolher foto", systemImage: "photo") { isPickingPhoto = true }
            Button("Colar foto", systemImage: "doc.on.clipboard") {
                let content = UIPasteboard.general.image?.jpegData(compressionQuality: 0.95)
                Task { await setPhoto(content) }
            }
            if photos.url(of: dish) != nil {
                Button("Remover foto", systemImage: "trash", role: .destructive) { photos.remove(dish) }
            }
        }
        .photosPicker(isPresented: $isPickingPhoto, selection: $pickedItem, matching: .images)
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            pickedItem = nil
            Task { await setPhoto(try? await item.loadTransferable(type: Data.self)) }
        }
        .alert(
            "Não consegui usar essa foto",
            isPresented: Binding { photoProblem != nil } set: { if !$0 { photoProblem = nil } }, presenting: photoProblem
        ) { _ in
        } message: {
            Text($0 == .cannotSave ? "Verifique se há espaço livre no iPhone." : "Tente outra imagem.")
        }
    }

    private func setPhoto(_ content: Data?) async {
        guard let content else {
            photoProblem = .notAnImage
            return
        }
        do { try await photos.set(content, for: dish) } catch { photoProblem = error }
    }
}
