import ChatGPT
import DietExchange
import PhotosUI
import SwiftUI
import VisionKit

/// Depois do login: de onde vem a dieta.
struct SourceStep: View {
    @State private var sheet: Sheet?
    @State private var isPickingPDF = false
    @State private var isPickingPhotos = false
    @State private var isAskingCamera = false
    @State private var photos: [PhotosPickerItem] = []
    /// Fotos do iCloud podem demorar a chegar.
    @State private var isOpening = false
    /// Já há uma dieta em uso, que outra IA pode ajustar.
    let hasDiet: Bool
    let problem: ChatGPTProblem?
    let onRetry: (() -> Void)?
    let onRead: (DietSource) -> Void
    let onProblem: (ChatGPTProblem) -> Void
    let onCreate: () -> Void
    let onOtherAI: () -> Void
    /// `nil` quando não há uma dieta anterior.
    let onRestore: (() -> Void)?

    private enum Sheet: Identifiable {
        case text, camera, account
        var id: Self { self }
    }

    var body: some View {
        ImportStep(title: "Traga sua\ndieta.") {
            Text("O ChatGPT lê e o app monta o cardápio.").foregroundStyle(.muted)
            if isOpening {
                LivingDot(size: 54).frame(maxWidth: .infinity).accessibilityElement().accessibilityLabel("Abrindo")
            } else if let problem {
                ProblemCard(problem: problem, onRetry: onRetry)
            }
            VStack(spacing: 8) {
                ChoiceRow(title: "Escolher um PDF", detail: "Com todas as páginas", symbol: "doc.text", isOn: true) {
                    isPickingPDF = true
                }
                .accessibilityRemoveTraits(.isSelected)
                ChoiceRow(title: "Tirar ou escolher fotos", detail: "Da folha impressa ou da tela", symbol: "camera") {
                    // Sem câmera, como no simulador, vai direto para as fotos.
                    if VNDocumentCameraViewController.isSupported { isAskingCamera = true } else { isPickingPhotos = true }
                }
                .confirmationDialog("Fotos da dieta", isPresented: $isAskingCamera) {
                    Button("Fotografar as folhas") { sheet = .camera }
                    Button("Escolher das fotos") { isPickingPhotos = true }
                }
                ChoiceRow(title: "Colar um texto", detail: "De uma mensagem ou de um e-mail", symbol: "text.alignleft") {
                    sheet = .text
                }
            }
            Text("Ou comece de outro jeito").display(.title3).padding(.top, 8).accessibilityAddTraits(.isHeader)
            VStack(spacing: 8) {
                ChoiceRow(title: "Montar do zero", detail: "Com seis perguntas rápidas", symbol: "checklist", pick: onCreate)
                ChoiceRow(title: "Usar outra IA", detail: hasDiet ? "Para montar ou ajustar sem o ChatGPT" : "Para montar sem o ChatGPT", symbol: "bubble", pick: onOtherAI)
                if let onRestore {
                    ChoiceRow(
                        title: "Voltar à dieta anterior", detail: "A que você usava antes desta",
                        symbol: "arrow.uturn.backward", pick: onRestore)
                }
            }
        } actions: {
            UsageLine { sheet = .account }
        }
        .disabled(isOpening)
        .fileImporter(isPresented: $isPickingPDF, allowedContentTypes: [.pdf]) { result in
            if case .success(let url) = result { read { () throws(DietSource.Unreadable) in try DietSource.pdf(at: url) } }
        }
        .photosPicker(
            isPresented: $isPickingPhotos, selection: $photos, maxSelectionCount: DietSource.maxPhotos, matching: .images)
        .onChange(of: photos) { _, items in
            guard !items.isEmpty else { return }
            photos = []
            read { () async throws(DietSource.Unreadable) in
                var contents: [Data] = []
                for item in items { contents.append((try? await item.loadTransferable(type: Data.self)) ?? Data()) }
                return try await DietSource.photos(contents)
            }
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .text:
                DietTextSheet(title: "Cole a sua dieta", prompt: "Refeições, horários e quantidades", action: "Ler com ChatGPT") {
                    onRead(.text($0))
                }
            case .camera:
                PageCamera { pages in
                    read { () async throws(DietSource.Unreadable) in try await DietSource.photos(pages) }
                }
                .ignoresSafeArea()
            case .account: ChatGPTSheet()
            }
        }
    }

    private func read(_ load: @escaping () async throws(DietSource.Unreadable) -> DietSource) {
        isOpening = true
        Task {
            defer { isOpening = false }
            do throws(DietSource.Unreadable) {
                onRead(try await load())
            } catch {
                onProblem(ChatGPTProblem("Não consegui abrir", [error.message]))
            }
        }
    }
}

/// Avisa que o pedido conta no plano, perto de onde ele é feito.
struct UsageLine: View {
    let onManage: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text("Usando o plano ChatGPT").foregroundStyle(.muted)
            Button("Gerenciar", action: onManage).fontWeight(.semibold).foregroundStyle(.leaf).frame(minHeight: 44)
        }
        .font(.footnote)
        .frame(maxWidth: .infinity)
    }
}

/// Uma folha para escrever ou colar: a dieta em texto ou o que corrigir nela.
struct DietTextSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var isWriting: Bool
    let title: String
    let prompt: String
    let action: String
    let onSend: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).display(.title2).accessibilityAddTraits(.isHeader)
            TextField(title, text: $text, prompt: Text(prompt), axis: .vertical)
                .lineLimit(5...14)
                .accessibilityLabel(title)
                .focused($isWriting)
                .padding(16)
                .background(Color.ground, in: .rect(cornerRadius: 22))
            // A pílula vira o círculo que gira, e a espera continua na leitura.
            MorphingPill(kind: .filled, ending: .spinner) {
                dismiss()
                onSend(text)
            } label: {
                Text(action)
            }
            .display(.title3)
            .disabled(isEmpty)
            .opacity(isEmpty ? 0.4 : 1)
        }
        .padding(20)
        .padding(.top, 10)
        .frame(maxHeight: .infinity, alignment: .top)
        // Uma altura só: na do meio, a folha anda com o teclado e o botão foge do toque.
        .presentationDetents([.large])
        .presentationBackground(.white)
        .foregroundStyle(.ink)
        .onAppear { isWriting = true }
    }

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// A câmera de documentos do iOS: acha a folha, endireita e aceita várias páginas.
private struct PageCamera: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onPages: ([Data]) -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: { dismiss() }, onPages: onPages) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        private let dismiss: () -> Void
        private let onPages: ([Data]) -> Void

        init(dismiss: @escaping () -> Void, onPages: @escaping ([Data]) -> Void) {
            (self.dismiss, self.onPages) = (dismiss, onPages)
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            let pages = (0..<min(scan.pageCount, DietSource.maxPhotos)).map {
                scan.imageOfPage(at: $0).jpegData(compressionQuality: 0.9) ?? Data()
            }
            dismiss()
            onPages(pages)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { dismiss() }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: any Error) {
            dismiss()
        }
    }
}
