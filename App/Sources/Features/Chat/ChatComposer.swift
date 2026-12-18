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
    var dictation: ChatDictation?
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// A altura de uma linha do campo.
    @ScaledMetric(relativeTo: .body) private var line: CGFloat = 21
    @State private var transcriptHeight: CGFloat = 0
    @State private var selection: TextSelection?
    @State private var isShooting = false
    @State private var isPicking = false
    @State private var isPickingPDF = false
    @State private var failure: String?
    /// Segurar o microfone dita; soltar conclui e envia. O toque continua ditando para revisar.
    @State private var hold = Hold()

    private struct Hold {
        var timer: Task<Void, Never>?
        /// O ditado começou pelo dedo parado no botão.
        var isOn = false
        /// Soltou: assim que a fala virar texto, ele vai.
        var sendsWhenDone = false
    }

    private var isEmpty: Bool { attachment == nil && text.allSatisfy(\.isWhitespace) }

    private var isListening: Bool { dictation?.active == true }

    /// O que muda a forma do campo. Tudo se move junto.
    private var shape: [Bool] { [isListening, isEmpty, isAnswering, attachment != nil] }

    /// O campo é um objeto só: ouvir, revisar e esperar mudam o que ele faz, nunca o lugar das coisas nele.
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let attachment { preview(attachment).disabled(isListening).transition(.mist) }
            HStack(alignment: .bottom, spacing: 0) {
                if canAttach { leading }
                words.padding(.vertical, 11).padding(.leading, canAttach ? 2 : 14).padding(.trailing, 4)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                if let dictation, !isAnswering, isListening || !isEmpty { voice(dictation) }
                main
            }
        }
        .padding(5)
        .background {
            ZStack {
                if let listener = dictation?.listener { VoiceGlow(listener: listener).transition(.opacity) }
                RoundedRectangle(cornerRadius: 27).fill(.white)
                    .shadow(color: .ink.opacity(0.07), radius: 14, y: 5)
            }
        }
        .animation(reduceMotion ? nil : .flow, value: shape)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: isListening)
        .padding(.bottom, isWriting.wrappedValue ? 8 : 0)
        .onChange(of: isListening) { wasListening, isListening in
            guard wasListening, !isListening, hold.sendsWhenDone else { return }
            hold.sendsWhenDone = false
            if !isEmpty { onSend() }
        }
        .onChange(of: phase) {
            if phase == .background || phase == .inactive && dictation?.listener?.state == .listening {
                dictation?.keep($text)
            }
        }
        .onDisappear { dictation?.keep($text) }
        .onChange(of: text.isEmpty && !isWriting.wrappedValue) { _, empty in
            if empty, let dictation, dictation.reviewing, !dictation.active { dictation.reset() }
        }
        .alert("Ditado indisponível", isPresented: Binding { dictation?.failure != nil } set: { if !$0 { dictation?.failure = nil } }) {
            Button("Entendi") {}
        } message: { Text(dictation?.failure?.message ?? "") }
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

    private var field: some View {
        TextField("Mensagem", text: $text, selection: $selection, prompt: Text(prompt), axis: .vertical)
            .lineLimit(1...5)
            .focused(isWriting)
            .submitLabel(dictation?.reviewing == true ? .return : .send)
            .accessibilityLabel("Mensagem")
            .onChange(of: text) { old, new in
                // Os atalhos preenchem a frase inteira antes de o teclado se abrir.
                if dictation != nil, old.isEmpty, new.count > 1 {
                    selection = TextSelection(insertionPoint: new.endIndex)
                }
                guard dictation?.reviewing != true, isWriting.wrappedValue,
                      new.count == old.count + 1, new.last?.isNewline == true else { return }
                text = old
                if !isEmpty, !isAnswering { onSend() }
            }
    }

    private func begin(_ dictation: ChatDictation) {
        dictation.begin($text, selection: isWriting.wrappedValue ? selection : nil)
        selection = nil
        isWriting.wrappedValue = false
    }

    /// O texto ditado ocupa exatamente o lugar do campo: ao concluir, as palavras não se mexem.
    private var words: some View {
        ZStack(alignment: .topLeading) {
            field.opacity(isListening ? 0 : 1)
                .animation(nil, value: isListening)
                .disabled(isListening).accessibilityHidden(isListening)
                .frame(maxHeight: isListening ? line : nil, alignment: .top)
                .task(id: isWriting.wrappedValue) {
                    // Ao apresentar o teclado, o iOS recria a seleção do campo multilinha.
                    guard dictation?.reviewing == true, isWriting.wrappedValue else { return }
                    await Task.yield()
                    guard !Task.isCancelled, isWriting.wrappedValue else { return }
                    if case .selection(let range) = selection?.indices,
                       !range.isEmpty || range.lowerBound != text.startIndex { return }
                    selection = TextSelection(insertionPoint: text.endIndex)
                }
            if let dictation, isListening { transcript(dictation).transition(.identity) }
        }
    }

    private func transcript(_ session: ChatDictation) -> some View {
        let heard = session.preview
        let isReady = session.listener?.state == .listening
        return ScrollView {
            ZStack(alignment: .topLeading) {
                if heard.isEmpty {
                    Text(isReady ? hold.isOn ? "Solte para enviar" : "Fale no seu ritmo…" : " ").foregroundStyle(.muted).transition(.mist)
                } else {
                    ArrivingText(Text(heard), count: heard.unicodeScalars.count, from: text.unicodeScalars.count)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { transcriptHeight = $0 }
            .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: heard.isEmpty)
            .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: isReady)
        }
        // Até encher o campo, a linha nova se revela embaixo; depois, as primeiras é que saem por cima.
        .defaultScrollAnchor(transcriptHeight > line * 5 ? .bottom : .top, for: .sizeChanges)
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .frame(height: min(line * 5, max(line, transcriptHeight)))
        .animation(reduceMotion ? nil : .flow, value: transcriptHeight)
    }

    /// O "+" gira e vira o "x" que cancela o ditado.
    private var leading: some View {
        ZStack {
            if let dictation, isListening {
                Button { dictation.cancel() } label: { Color.clear.frame(width: 44, height: 44).contentShape(.rect) }
                    .accessibilityLabel("Cancelar ditado")
            } else {
                attachMenu
            }
            Image(systemName: "plus").font(.title3.weight(.medium))
                .foregroundStyle(isListening ? Color.muted : .ink)
                .rotationEffect(.degrees(isListening ? 135 : 0))
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    /// Entre o texto e o botão: as ondas da voz ou o microfone para ditar mais.
    private func voice(_ dictation: ChatDictation) -> some View {
        ZStack {
            if let listener = dictation.listener {
                VoiceBars(listener: listener).transition(.mist)
            } else {
                Button { begin(dictation) } label: {
                    Image(systemName: "mic").font(.title3).foregroundStyle(.leaf).frame(width: 40, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityLabel("Ditar mais").transition(.mist)
            }
        }
        .frame(width: 40, height: 44)
        .transition(.scale(scale: 0.4, anchor: .trailing).combined(with: .opacity))
    }

    /// O botão da vez, sempre no mesmo ponto: ditar, concluir, enviar, parar.
    private var main: some View {
        let (symbol, label): (String, String) =
            if isListening { ("checkmark", "Concluir") } else if isAnswering { ("stop.fill", "Parar") } else if isEmpty, dictation != nil {
                ("mic.fill", "Ditar")
            } else { ("arrow.up", "Enviar") }
        return Button {
            if let dictation, isListening { dictation.finish() } else if isAnswering { onStop() } else if isEmpty, let dictation {
                begin(dictation)
            } else { onSend() }
        } label: {
            Image(systemName: symbol).font(.body.weight(.bold)).foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace.downUp))
                .frame(width: 44, height: 44).background(Color.leaf, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(Press())
        .simultaneousGesture(holdToTalk)
        .accessibilityLabel(label)
        .accessibilityHint(label == "Ditar" ? "Ou segure para falar e solte para enviar" : "")
        .disabled(isListening ? !hold.isOn && (dictation?.listener?.state != .listening || dictation?.finishing == true)
            : !isAnswering && isEmpty && dictation == nil)
    }

    /// Parado no botão por um instante, com o campo vazio, começa a ouvir. Ao soltar, conclui; quem envia é a volta do texto.
    private var holdToTalk: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { _ in
                guard hold.timer == nil, !hold.isOn, let dictation, isEmpty, !isListening, !isAnswering else { return }
                hold.timer = Task {
                    guard (try? await Task.sleep(for: .milliseconds(300))) != nil else { return }
                    hold.isOn = true
                    begin(dictation)
                }
            }
            .onEnded { _ in
                hold.timer?.cancel()
                hold.timer = nil
                guard hold.isOn else { return }
                hold.isOn = false
                hold.sendsWhenDone = true
                finishWhenReady()
            }
    }

    /// Soltar logo depois de segurar pode chegar antes de o microfone abrir.
    private func finishWhenReady() {
        Task {
            for _ in 0..<40 {
                guard let dictation, dictation.active else { return }
                if dictation.listener?.state == .listening {
                    dictation.finish()
                    return
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
            dictation?.cancel()
            hold.sendsWhenDone = false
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
            Color.clear.frame(width: 44, height: 44).contentShape(.rect)
        }
        .accessibilityLabel("Anexar foto ou PDF")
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

/// O botão cede sob o dedo.
private struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}
