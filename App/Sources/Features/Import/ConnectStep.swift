import ChatGPT
import DietExchange
import SwiftUI

/// Antes do login: o que ele dá, e os caminhos de quem não quer entrar.
struct ConnectStep: View {
    @State private var isOpeningFile = false
    let problem: ChatGPTProblem?
    let onFailure: (ChatGPTFailure?) -> Void
    let onFile: (String) -> Void
    let onOtherAI: () -> Void

    var body: some View {
        ImportStep(title: "Sua IA monta.\nO app segue.") {
            Text("Entre com a sua conta e o ChatGPT lê a dieta aqui mesmo.").foregroundStyle(.muted)
            if let problem { ProblemCard(problem: problem) }
            VStack(spacing: 0) {
                gain("doc.text", "Traz a sua dieta", "De um PDF, de uma foto ou de um texto")
                Hairline()
                gain("checklist", "Monta o cardápio", "Com pratos, horários, água e vitaminas")
                Hairline()
                gain("pencil", "Corrige quando você pede", "Em uma frase, sem copiar e colar")
            }
            .background(.white, in: .rect(cornerRadius: 22))
        } actions: {
            ChatGPTButton(onFailure: onFailure)
            Text("Usa o seu plano do ChatGPT. Sem chave de API.").font(.footnote).foregroundStyle(.muted)
            Button("Usar outra IA", action: onOtherAI)
                .font(.body.weight(.semibold))
                .buttonStyle(.pill(.soft, height: 50))
            Button("Abrir um arquivo") { isOpeningFile = true }
                .font(.callout.weight(.semibold))
                .buttonStyle(.pill(.plain, height: 44))
        }
        .fileImporter(isPresented: $isOpeningFile, allowedContentTypes: [.json, .plainText]) { result in
            if case .success(let url) = result { onFile(String(decoding: url.contents ?? Data(), as: UTF8.self)) }
        }
    }

    private func gain(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 16) {
            Image(systemName: symbol).font(.title3).foregroundStyle(.leaf).frame(width: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).display(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .accessibilityElement(children: .combine)
    }
}
