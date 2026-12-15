import PhotosUI
import SwiftUI

/// Uma foto do que foi comido: da câmera ou das fotos do aparelho.
struct PlatePhotoButton: View {
    @State private var isAsking = false
    @State private var isShooting = false
    @State private var isPicking = false
    let onPick: (Data) -> Void

    var body: some View {
        Button {
            // Sem câmera, como no simulador, vai direto para as fotos.
            if UIImagePickerController.isSourceTypeAvailable(.camera) { isAsking = true } else { isPicking = true }
        } label: {
            Label("Foto do prato", systemImage: "camera")
        }
        .buttonStyle(.pill(.soft, height: 48))
        .confirmationDialog("Foto do prato", isPresented: $isAsking) {
            Button("Fotografar") { isShooting = true }
            Button("Escolher das fotos") { isPicking = true }
        }
        .photoIntake(isShooting: $isShooting, isPicking: $isPicking, onPick: onPick)
    }
}

extension View {
    /// Abre a câmera ou as fotos do aparelho e entrega uma foto. Vazia quando ela não abre: quem recebe explica.
    func photoIntake(isShooting: Binding<Bool>, isPicking: Binding<Bool>, onPick: @escaping (Data) -> Void) -> some View {
        modifier(PhotoIntake(isShooting: isShooting, isPicking: isPicking, onPick: onPick))
    }
}

private struct PhotoIntake: ViewModifier {
    @State private var picked: PhotosPickerItem?
    @Binding var isShooting: Bool
    @Binding var isPicking: Bool
    let onPick: (Data) -> Void

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: $isPicking, selection: $picked, matching: .images)
            .onChange(of: picked) { _, item in
                guard let item else { return }
                picked = nil
                Task { onPick((try? await item.loadTransferable(type: Data.self)) ?? Data()) }
            }
            .fullScreenCover(isPresented: $isShooting) { PlateCamera(onPick: onPick).ignoresSafeArea() }
    }
}

private struct PlateCamera: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onPick: (Data) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let camera = UIImagePickerController()
        camera.sourceType = .camera
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: { dismiss() }, onPick: onPick) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        private let dismiss: () -> Void
        private let onPick: (Data) -> Void

        init(dismiss: @escaping () -> Void, onPick: @escaping (Data) -> Void) { (self.dismiss, self.onPick) = (dismiss, onPick) }

        func imagePickerController(
            _ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            dismiss()
            onPick((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.9) ?? Data())
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { dismiss() }
    }
}
