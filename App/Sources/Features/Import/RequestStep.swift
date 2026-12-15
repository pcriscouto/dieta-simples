import DietDomain
import DietExchange
import SwiftUI

/// Primeira etapa: copiar o pedido e trazer a resposta.
struct RequestStep: View {
    @State private var request = AIRequest.transcribe
    @State private var isCopied = false
    @State private var isOpeningFile = false
    /// A dieta em uso, que "Ajustar a atual" leva junto.
    let current: Diet?
    let failure: DietImporter.Failure?
    let onAnswer: (String) -> Void
    /// `nil` quando não há uma dieta anterior.
    let onRestore: (() -> Void)?

    private let instructions = [
        "Copie o pedido e cole na sua IA.", "Converse até a dieta ficar do seu jeito.", "Copie a resposta e cole aqui.",
    ]

    var body: some View {
        ImportStep(title: "Sua IA monta.\nO app segue.") {
            Text("Funciona com ChatGPT, Claude, Gemini ou a que você já usa.").foregroundStyle(.muted)
            if let failure { FailureCard(failure: failure) { isCopied = true } }
            VStack(spacing: 8) {
                ForEach(AIRequest.allCases.filter { $0 != .adjust || current != nil }, id: \.self) { item in
                    ChoiceRow(title: item.title, detail: item.detail, isOn: item == request) {
                        request = item
                        isCopied = false
                    }
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(instructions.enumerated()), id: \.offset) { index, text in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(index + 1)").display(.headline).foregroundStyle(.leaf)
                        Text(text)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.top, 8)
            if let onRestore {
                Button(action: onRestore) { Label("Voltar à dieta anterior", systemImage: "arrow.uturn.backward") }
                    .font(.callout.weight(.semibold))
                    .buttonStyle(.pill(.white, height: 48))
            }
        } actions: {
            // O botão verde é sempre o próximo passo.
            Button(isCopied ? "Pedido copiado" : "Copiar pedido") {
                UIPasteboard.general.string = request.text(for: current)
                withAnimation { isCopied = true }
            }
            .buttonStyle(.pill(isCopied ? .soft : .filled))
            .sensoryFeedback(.success, trigger: isCopied) { _, copied in copied }
            Button("Colar resposta") { onAnswer(UIPasteboard.general.string ?? "") }
                .buttonStyle(.pill(isCopied ? .filled : .soft))
            Button("Abrir um arquivo") { isOpeningFile = true }
                .font(.callout.weight(.semibold))
                .buttonStyle(.pill(.plain, height: 44))
        }
        .fileImporter(isPresented: $isOpeningFile, allowedContentTypes: [.json, .plainText]) { result in
            // Vazio quando não é texto: a leitura explica que não há dieta ali.
            if case .success(let url) = result { onAnswer(String(decoding: url.contents ?? Data(), as: UTF8.self)) }
        }
    }
}

extension URL {
    /// De um arquivo escolhido no app Arquivos, que só abre com a permissão do iOS.
    var contents: Data? {
        let hasAccess = startAccessingSecurityScopedResource()
        defer { if hasAccess { stopAccessingSecurityScopedResource() } }
        return try? Data(contentsOf: self)
    }
}

extension AIRequest {
    fileprivate var title: String {
        switch self {
        case .transcribe: "Passar minha dieta"
        case .create: "Montar do zero"
        case .adjust: "Ajustar a atual"
        }
    }

    fileprivate var detail: String {
        switch self {
        case .transcribe: "Do nutricionista, de um PDF ou de uma foto"
        case .create: "A IA pergunta sua rotina e seu treino"
        case .adjust: "Leva a dieta de hoje junto no pedido"
        }
    }
}

private struct FailureCard: View {
    let failure: DietImporter.Failure
    let onCopy: () -> Void

    private let limit = 5

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Não consegui ler a dieta").display(.headline)
            ForEach(Array(failure.messages.prefix(limit).enumerated()), id: \.offset) { _, message in
                Text(message).font(.subheadline)
            }
            if failure.messages.count > limit {
                Text("E mais \(failure.messages.count - limit).").font(.subheadline).foregroundStyle(.muted)
            }
            if failure.isFixable {
                Button("Copiar correção para a IA") {
                    UIPasteboard.general.string = AIRequest.correction(of: failure)
                    withAnimation(.default, onCopy)
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.pill(.soft, height: 44))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(.white, in: .rect(cornerRadius: 22))
    }
}
