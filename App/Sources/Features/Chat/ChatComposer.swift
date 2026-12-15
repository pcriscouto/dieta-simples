import ChatGPT
import SwiftUI

/// O campo de escrever, com o anexo e o botão de enviar.
struct ChatComposer: View {
    @Binding var text: String
    @Binding var attachment: Conversation.Attachment?
    let prompt: String
    var canAttach = true
    let isAnswering: Bool
    let isWriting: FocusState<Bool>.Binding
    let onSend: () -> Void
    let onStop: () -> Void
    /// Começa a conversa por voz. `nil` onde só dá para escrever.
    var onTalk: (() -> Void)?
    @State private var isShooting = false
    @State private var isPicking = false
    @State private var isPickingPDF = false
    @State private var failure: String?

    private var isEmpty: Bool { attachment == nil && text.allSatisfy(\.isWhitespace) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let attachment { preview(attachment) }
            HStack(alignment: .bottom, spacing: 4) {
                if canAttach { attachMenu }
                TextField("Mensagem", text: $text, prompt: Text(prompt), axis: .vertical)
                    .lineLimit(1...5)
                    .focused(isWriting)
                    .submitLabel(.send)
                    .accessibilityLabel("Mensagem")
                    .onChange(of: text) { old, new in
                        // "Enviar" no teclado escreve uma quebra de linha. Um texto colado pode ter as dele.
                        guard new.count == old.count + 1, new.last?.isNewline == true else { return }
                        text = old
                        if !isEmpty, !isAnswering { onSend() }
                    }
                    .padding(.vertical, 11)
                    .padding(.leading, canAttach ? 0 : 14)
                    .frame(maxWidth: .infinity, minHeight: 44)
                if isAnswering {
                    round("stop.fill", "Parar", action: onStop)
                } else if isEmpty, let onTalk {
                    round("mic.fill", "Falar", action: onTalk)
                } else {
                    round("arrow.up", "Enviar", action: onSend).disabled(isEmpty)
                }
            }
        }
        .padding(5)
        .background(.white, in: .rect(cornerRadius: 27))
        .padding(.bottom, isWriting.wrappedValue ? 8 : 0)
        .photoIntake(isShooting: $isShooting, isPicking: $isPicking, onPick: usePhoto)
        .fileImporter(isPresented: $isPickingPDF, allowedContentTypes: [.pdf]) { result in
            guard case .success(let url) = result else { return }
            do throws(DietSource.Unreadable) {
                let pdf = try DietSource.pdf(at: url)
                attachment = .init(title: pdf.title, image: nil, input: pdf.input[0])
            } catch {
                failure = error.message
            }
        }
        .alert("Não consegui abrir", isPresented: Binding { failure != nil } set: { if !$0 { failure = nil } }) {
            Button("Entendi") {}
        } message: {
            Text(failure ?? "")
        }
    }

    private var attachMenu: some View {
        Menu {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Fotografar", systemImage: "camera") { isShooting = true }
            }
            Button("Escolher das fotos", systemImage: "photo") { isPicking = true }
            Button("Escolher um PDF", systemImage: "doc.text") { isPickingPDF = true }
        } label: {
            Image(systemName: "plus").font(.title3.weight(.medium)).foregroundStyle(.ink).frame(width: 44, height: 44).contentShape(.rect)
        }
        .accessibilityLabel("Anexar foto ou PDF")
    }

    private func round(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.body.weight(.bold)).foregroundStyle(.white)
                .frame(width: 44, height: 44).background(Color.leaf, in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func preview(_ attachment: Conversation.Attachment) -> some View {
        HStack(spacing: 10) {
            if let image = attachment.image {
                Image(uiImage: image).resizable().scaledToFill().frame(width: 48, height: 48).clipShape(.rect(cornerRadius: 12))
            } else {
                Image(systemName: "doc.text").font(.title3).foregroundStyle(.leaf)
            }
            Text(attachment.title).font(.subheadline).lineLimit(1)
            Spacer(minLength: 4)
            Button("Tirar o anexo", systemImage: "xmark") { self.attachment = nil }
                .labelStyle(.iconOnly).foregroundStyle(.muted).frame(width: 44, height: 44).contentShape(.rect)
                .buttonStyle(.plain)
        }
        .padding(.leading, 12)
        .padding(.top, 4)
    }

    private func usePhoto(_ data: Data) {
        Task {
            // Refazer a imagem também tira o local e a data em que ela foi tirada.
            guard let image = await UIImage.reduced(from: data, maxPixels: 1536), let data = image.jpegData(compressionQuality: 0.8) else {
                failure = "Esta foto não abre. Escolha outra."
                return
            }
            attachment = .init(title: "Foto", image: image, input: .jpeg(data))
        }
    }
}
