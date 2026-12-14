import DietApplication
import DietDomain
import SwiftUI

/// A pessoa arrasta e aproxima a imagem até o prato encaixar no círculo.
struct PhotoFramingView: View {
    @Environment(\.dismiss) private var dismiss
    let dish: String
    let image: UIImage
    let onUse: (PhotoCrop) async throws(PhotoLibrary.Failure) -> Void

    @State private var crop: PhotoCrop
    @State private var isSaving = false
    @State private var problem: PhotoLibrary.Failure?
    // Voltam a `nil` sozinhos, mesmo quando o sistema interrompe o gesto.
    @GestureState private var drag: CGSize?
    @GestureState private var pinch: Double?

    init(
        dish: String, image: UIImage, crop: PhotoCrop = PhotoCrop(),
        onUse: @escaping (PhotoCrop) async throws(PhotoLibrary.Failure) -> Void
    ) {
        self.dish = dish
        self.image = image
        self.onUse = onUse
        _crop = State(initialValue: crop)
    }

    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Text("Encaixe o prato").display(.title2).accessibilityAddTraits(.isHeader)
                Text("\(dish). Arraste e aproxime até ele preencher o círculo.")
                    .font(.subheadline)
                    .foregroundStyle(.muted)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            GeometryReader { proxy in
                canvas(proxy.size, side: max(min(proxy.size.width - 40, proxy.size.height - 16), 1))
            }
            zoom.padding(.horizontal, 28)
            HStack(spacing: 10) {
                Button("Cancelar") { dismiss() }.buttonStyle(.pill(.soft))
                Button("Usar foto", action: use).buttonStyle(.pill(.filled))
            }
            .display(.headline)
            .disabled(isSaving)
            .padding(.horizontal, 20)
        }
        .padding(.vertical, 20)
        .foregroundStyle(.ink)
        .background(.ground)
        .photoProblem($problem)
    }

    /// A imagem inteira, apagada fora do círculo.
    private func canvas(_ area: CGSize, side: Double) -> some View {
        CroppedImage(image: image, crop: crop, side: side)
            .frame(width: area.width, height: area.height)
            .overlay {
                Rectangle()
                    .fill(.ground.opacity(0.8))
                    .reverseMask { Circle().frame(width: side, height: side) }
                Circle().strokeBorder(.leaf, lineWidth: 2.5).frame(width: side, height: side)
            }
            .clipped()
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0).updating($drag) { value, drag, _ in drag = value.translation }
                    .simultaneously(with: MagnifyGesture().updating($pinch) { value, pinch, _ in pinch = value.magnification })
            )
            .onChange(of: drag) { old, new in
                guard let new else { return }
                let step = CGSize(width: new.width - (old?.width ?? 0), height: new.height - (old?.height ?? 0))
                crop.move(by: step, frame: side, in: image.size)
            }
            .onChange(of: pinch) { old, new in
                if let new { crop.setZoom(crop.zoom * new / (old ?? 1), in: image.size) }
            }
            .accessibilityHidden(true)
    }

    private var zoom: some View {
        Slider(
            value: Binding { crop.zoom } set: { crop.setZoom($0, in: image.size) }, in: 1...PhotoCrop.maxZoom
        ) {
            Text("Aproximar")
        } minimumValueLabel: {
            Image(systemName: "minus.magnifyingglass")
        } maximumValueLabel: {
            Image(systemName: "plus.magnifyingglass")
        }
        .tint(.leaf)
        .foregroundStyle(.muted)
    }

    private func use() {
        isSaving = true
        Task {
            do throws(PhotoLibrary.Failure) {
                try await onUse(crop)
                dismiss()
            } catch {
                problem = error
                isSaving = false
            }
        }
    }
}

/// A imagem no tamanho em que o recorte mede `side`, com o centro dele no centro da vista. Não corta as sobras.
struct CroppedImage: View {
    let image: UIImage
    let crop: PhotoCrop
    let side: Double

    var body: some View {
        let scale = side / crop.rect(in: image.size).width
        let shown = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        Image(uiImage: image)
            .resizable()
            .frame(width: shown.width, height: shown.height)
            .offset(x: (0.5 - crop.center.x) * shown.width, y: (0.5 - crop.center.y) * shown.height)
            .frame(width: side, height: side)
    }
}

extension View {
    func photoProblem(_ problem: Binding<PhotoLibrary.Failure?>) -> some View {
        alert(
            "Não consegui salvar essa foto",
            isPresented: Binding { problem.wrappedValue != nil } set: { if !$0 { problem.wrappedValue = nil } },
            presenting: problem.wrappedValue
        ) { _ in
        } message: {
            Text($0 == .cannotSave ? "Verifique se há espaço livre no iPhone." : "Tente outra imagem.")
        }
    }

    /// Abre um buraco com a forma dada.
    fileprivate func reverseMask(@ViewBuilder _ hole: () -> some View) -> some View {
        mask {
            Rectangle().overlay { hole().blendMode(.destinationOut) }.compositingGroup()
        }
    }
}
