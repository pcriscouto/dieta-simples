import ChatGPT
import DietApplication
import DietDomain
import DietExchange
import PhotosUI
import SwiftUI

/// Os pratos sem foto: o iOS cria uma imagem com vários, e o app separa prato a prato. Também dá para levar o pedido a
/// outra IA e trazer a imagem pronta.
struct PhotoRequestSheet: View {
    @Environment(PhotoLibrary.self) private var photos
    @Environment(ChatGPTSession.self) private var chatGPT
    @Environment(\.dismiss) private var dismiss
    @Environment(\.supportsImagePlayground) private var hasImagePlayground
    let dishes: [MealOption]
    /// Vindo da Conversa, logo depois de o prato entrar: já começa a criar, sem pedir mais um toque.
    var startsAtOnce = false

    /// O último pedido copiado. Fica guardado porque a imagem pode voltar depois de o app ser fechado.
    @AppStorage("pratosDoPedidoDeFotos") private var requested = ""
    @State private var copied: String?
    @State private var pickedItem: PhotosPickerItem?
    /// A imagem escolhida e o prato de cada célula.
    @State private var review: (draft: PhotoDraft, dishes: [MealOption?], grid: PhotoGrid, isCreated: Bool)?
    @State private var isUnreadable = false
    @State private var isCreating = false
    /// Os pratos da imagem em criação e a descrição de cada um.
    @State private var creating: [MealOption] = []
    @State private var descriptions: [String] = []
    /// O ChatGPT está descrevendo os pratos.
    @State private var isDescribing = false
    /// O iOS não diz se recusou ou se a pessoa desistiu; nos dois casos, o próximo passo é criar um prato por vez.
    @State private var wasClosed = false
    @State private var refused: Set<String> = []
    /// A pessoa não gostou das fotos criadas.
    @State private var wantsAnother = false

    /// O simulador pode não ter o Image Playground; os testes param antes de abri-lo.
    private var canCreate: Bool { hasImagePlayground || Launch.isTest }
    private var missing: [MealOption] { dishes.filter { photos.image(of: $0) == nil } }

    var body: some View {
        let request = PhotoRequest(missing: missing, refused: refused)
        let isCopied = copied == request.key
        FittedSheet {
            VStack(alignment: .leading, spacing: 10) {
                Text(request.title).display(.title2).accessibilityAddTraits(.isHeader)
                if canCreate {
                    names(request.studio).padding(.bottom, 8)
                    if wasClosed, request.studio.count > 1 {
                        Text("Não criou? Toque em um prato para tentar só ele.").font(.subheadline).foregroundStyle(.muted)
                    }
                    if isDescribing {
                        LivingDot(size: 54).frame(maxWidth: .infinity)
                            .accessibilityElement().accessibilityLabel("Preparando as fotos")
                    } else {
                        Button(request.createTitle) { create(request.studio) }.display(.title3).buttonStyle(.pill(.filled))
                    }
                    Text("Ou com o ChatGPT ou outra IA").font(.subheadline).foregroundStyle(.muted).padding(.top, 10)
                } else {
                    Text(request.explanation).font(.body).foregroundStyle(.muted).fixedSize(horizontal: false, vertical: true)
                        .padding(.bottom, 8)
                }
                Button(isCopied ? "Pedido copiado" : request.copyTitle) {
                    UIPasteboard.general.string = AIRequest.photos(of: request.batch)
                    copied = request.key
                    requested = request.key
                }
                .buttonStyle(.pill(isCopied || canCreate ? .soft : .filled))
                PhotosPicker(selection: $pickedItem, matching: .images) { Text("Adicionar a imagem pronta") }
                    .buttonStyle(.pill(isCopied && !canCreate ? .filled : .soft))
            }
            .font(.body.weight(.semibold))
        }
        .onChange(of: pickedItem) { _, item in
            guard let item else { return }
            pickedItem = nil
            let dishes = request.expected(from: requested)
            Task {
                await check(try? await item.loadTransferable(type: Data.self), dishes, grid: PhotoGrid(dishes: dishes.count))
            }
        }
        .photoStudio(isPresented: $isCreating, descriptions: descriptions) { content in
            wasClosed = false
            Task { await check(content, creating, grid: .studio(dishes: creating.count), isCreated: true) }
        } onCancel: {
            wasClosed = true
            if creating.count == 1 { refused.formUnion(creating.map(\.slug)) }
        }
        .task(id: isDescribing) { if isDescribing { await describe() } }
        .task {
            // Os testes param antes do Image Playground.
            guard startsAtOnce, hasImagePlayground, !Launch.isTest, !request.studio.isEmpty else { return }
            // A folha termina de subir antes de a do iOS abrir por cima.
            try? await Task.sleep(for: .milliseconds(450))
            create(request.studio)
        }
        .fullScreenCover(isPresented: Binding { review != nil } set: { if !$0 { review = nil } }) {
            // Com todos os pratos prontos, não há mais o que pedir.
            if missing.isEmpty { dismiss() }
            if wantsAnother { (wantsAnother, isCreating) = (false, true) }
        } content: {
            if let review {
                PhotoSheetView(
                    image: review.draft.image, dishes: review.dishes, grid: review.grid,
                    onRedo: review.isCreated ? { wantsAnother = true } : nil
                ) { crops async throws(PhotoLibrary.Failure) in
                    try await photos.set(review.draft.content, crops: crops)
                }
            }
        }
        .alert("Não consegui usar essa imagem", isPresented: $isUnreadable) {
        } message: {
            Text("Tente outra imagem.")
        }
    }

    /// Os pratos desta imagem, já na ordem em que voltam.
    private func names(_ dishes: [MealOption]) -> some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(dishes, id: \.slug) { dish in
                Button { create([dish]) } label: {
                    VStack(spacing: 6) {
                        Plate(dish: dish).frame(width: 64)
                        Text(dish.name).font(.caption.weight(.semibold)).multilineTextAlignment(.center).lineLimit(3)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Cria só esta foto")
            }
        }
        .disabled(isDescribing)
    }

    private func create(_ dishes: [MealOption]) {
        creating = dishes
        descriptions = dishes.map(PhotoPrompt.fallback)
        if chatGPT.isConnected { isDescribing = true } else { isCreating = true }
    }

    /// Com o ChatGPT, cada prato ganha uma descrição melhor. Se ele não responder logo, o nome do prato serve.
    private func describe() async {
        let asking = Task { [chatGPT, creating] in
            try await chatGPT.respond(instructions: PhotoPrompt.request, input: [.text(PhotoPrompt.list(creating))]) { _ in }
        }
        let limit = Task {
            try await Task.sleep(for: .seconds(25))
            asking.cancel()
        }
        let answer = await withTaskCancellationHandler { try? await asking.value } onCancel: { asking.cancel() }
        limit.cancel()
        guard !Task.isCancelled else { return }
        if let read = answer.flatMap({ PhotoPrompt.read($0, count: creating.count) }) { descriptions = read }
        isDescribing = false
        isCreating = true
    }

    private func check(_ content: Data?, _ dishes: [MealOption?], grid: PhotoGrid, isCreated: Bool = false) async {
        if let draft = await PhotoDraft(content) { review = (draft, dishes, grid, isCreated) } else { isUnreadable = true }
    }
}
