import DietApplication
import DietDomain
import SwiftUI

/// Confere as fotos separadas de uma imagem só, antes de salvar.
struct PhotoSheetView: View {
    private struct Piece: Identifiable {
        let dish: MealOption
        var crop: PhotoCrop
        /// Onde procurar o prato: a célula dele.
        let cell: CGRect
        /// A pessoa já ajustou: o app não mexe mais.
        var isAdjusted = false
        var id: String { dish.slug }
    }

    @Environment(\.dismiss) private var dismiss
    let image: UIImage
    /// `nil` quando a imagem veio pronta de fora.
    let onRedo: (() -> Void)?
    let onUse: ([(dish: MealOption, crop: PhotoCrop)]) async throws(PhotoLibrary.Failure) -> Void

    @State private var pieces: [Piece]
    @State private var adjusting: Piece?
    @State private var isSaving = false
    @State private var problem: PhotoLibrary.Failure?

    init(
        image: UIImage, dishes: [MealOption?], grid: PhotoGrid, onRedo: (() -> Void)? = nil,
        onUse: @escaping ([(dish: MealOption, crop: PhotoCrop)]) async throws(PhotoLibrary.Failure) -> Void
    ) {
        self.image = image
        self.onRedo = onRedo
        self.onUse = onUse
        _pieces = State(
            initialValue: dishes.enumerated().compactMap { index, dish in
                guard let dish else { return nil }
                return Piece(dish: dish, crop: grid.crop(of: index, in: image.size), cell: grid.cell(of: index, in: image.size))
            })
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 6) {
                    Text("Confira as fotos").display(.title2).accessibilityAddTraits(.isHeader)
                    Text("Toque em uma foto para ajustar.").font(.subheadline).foregroundStyle(.muted)
                }
                LazyVGrid(columns: [GridItem(spacing: 16, alignment: .top), GridItem(alignment: .top)], spacing: 22) {
                    ForEach(pieces) { piece in
                        Button { adjusting = piece } label: { label(piece) }
                            .buttonStyle(.plain)
                            .accessibilityHint("Ajustar a foto")
                    }
                }
            }
            .padding(20)
        }
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 10) {
                if onRedo != nil {
                    Button("Fechar", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.pill(.soft, fullWidth: false))
                }
                Button(onRedo == nil ? "Cancelar" : "Criar de novo") {
                    onRedo?()
                    dismiss()
                }
                .buttonStyle(.pill(.soft))
                Button(pieces.count == 1 ? "Usar foto" : "Usar \(pieces.count) fotos", action: use)
                    .buttonStyle(.pill(.filled))
            }
            .display(.headline)
            .disabled(isSaving)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.ground)
        }
        .foregroundStyle(.ink)
        .background(.ground)
        .fullScreenCover(item: $adjusting) { piece in
            PhotoFramingView(dish: piece.dish.name, image: image, crop: piece.crop) { crop in
                if let index = pieces.firstIndex(where: { $0.id == piece.id }) { (pieces[index].crop, pieces[index].isAdjusted) = (crop, true) }
            }
        }
        // O corte da grade aparece na hora; logo depois, cada círculo vai até o prato que o app achou na célula.
        .task { await findPlates() }
        .photoProblem($problem)
    }

    private func label(_ piece: Piece) -> some View {
        VStack(spacing: 8) {
            Color.soft
                .aspectRatio(1, contentMode: .fit)
                .overlay {
                    GeometryReader { CroppedImage(image: image, crop: piece.crop, side: $0.size.width) }
                }
                .clipShape(.circle)
            Text(piece.dish.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center)
        }
        .contentShape(.rect)
    }

    private func findPlates() async {
        for piece in pieces {
            guard let crop = await PlateFinder.crop(in: image, area: piece.cell), !Task.isCancelled,
                let index = pieces.firstIndex(where: { $0.id == piece.id }), !pieces[index].isAdjusted
            else { continue }
            withAnimation(.smooth(duration: 0.35)) { pieces[index].crop = crop }
        }
    }

    private func use() {
        isSaving = true
        Task {
            do throws(PhotoLibrary.Failure) {
                try await onUse(pieces.map { ($0.dish, $0.crop) })
                dismiss()
            } catch {
                problem = error
                isSaving = false
            }
        }
    }
}
