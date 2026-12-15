import ChatGPT
import DietExchange
import SwiftUI

extension ChatSharing {
    enum Key {
        static let diet = "conversa.dieta"
        static let log = "conversa.marcas"
        static let vitamins = "conversa.vitaminas"
    }

    /// A escolha feita na conta do ChatGPT. Sem escolha, a Conversa vê tudo.
    static var saved: ChatSharing {
        let isOn = { (key: String) in UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        return ChatSharing(diet: isOn(Key.diet), log: isOn(Key.log), vitamins: isOn(Key.vitamins))
    }
}

extension URL {
    /// Onde a pessoa vê e limita quanto cada app usa do plano.
    static let chatGPTUsage = URL(string: "https://chatgpt.com/settings/usage")!
}

/// A conta ligada ao app: qual é, o modelo, o uso e como sair.
struct ChatGPTSheet: View {
    @Environment(ChatGPTSession.self) private var chatGPT
    @Environment(\.dismiss) private var dismiss
    @AppStorage(ChatSharing.Key.diet) private var sharesDiet = true
    @AppStorage(ChatSharing.Key.log) private var sharesLog = true
    @AppStorage(ChatSharing.Key.vitamins) private var sharesVitamins = true
    @State private var isLeaving = false
    @State private var failure: String?

    var body: some View {
        FittedSheet {
            VStack(alignment: .leading, spacing: 16) {
                Text("ChatGPT").display(.title).accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    row {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(chatGPT.email ?? "Conta conectada").fontWeight(.semibold)
                            Text("Usando o plano ChatGPT").font(.subheadline).foregroundStyle(.muted)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(.leaf)
                    }
                    .accessibilityElement(children: .combine)
                    Hairline()
                    row {
                        Text("Modelo")
                        Spacer(minLength: 8)
                        modelMenu
                    }
                }
                .background(Color.ground, in: .rect(cornerRadius: 22))
                VStack(alignment: .leading, spacing: 8) {
                    Text("O que a Conversa pode ver").display(.title3).accessibilityAddTraits(.isHeader)
                    VStack(spacing: 0) {
                        share("Minha dieta", "Pratos, horários e quantidades", $sharesDiet)
                        Hairline()
                        share("O que eu marquei", "Refeições e água de 30 dias", $sharesLog)
                        Hairline()
                        share("Vitaminas", "Nomes, doses e horários", $sharesVitamins)
                    }
                    .background(Color.ground, in: .rect(cornerRadius: 22))
                    Text("Só vai junto quando você pergunta algo. Fotos e PDFs, só os que você escolher. Para calcular um prato, vão os nomes dos alimentos do app.")
                        .font(.footnote)
                        .foregroundStyle(.muted)
                        .padding(.horizontal, 4)
                }
                if let failure { Text(failure).font(.footnote.weight(.semibold)) }
                VStack(spacing: 6) {
                    Link("Gerenciar uso no ChatGPT", destination: .chatGPTUsage).buttonStyle(.pill(.soft, height: 50))
                    Button("Desconectar") { isLeaving = true }.buttonStyle(.pill(.plain, height: 44))
                }
                .font(.body.weight(.semibold))
            }
        }
        .task { try? await chatGPT.loadModels() }
        // A sessão terminou: quem abriu esta folha mostra o login.
        .onChange(of: chatGPT.isConnected) { if !chatGPT.isConnected { dismiss() } }
        .alert("Desconectar o ChatGPT?", isPresented: $isLeaving) {
            Button("Desconectar", role: .destructive, action: leave)
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Sua dieta e seu histórico continuam no iPhone.")
        }
    }

    private func row(@ViewBuilder content: () -> some View) -> some View {
        HStack { content() }.padding(.horizontal, 18).padding(.vertical, 8).frame(minHeight: 58)
    }

    private func share(_ title: String, _ detail: String, _ isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).fontWeight(.semibold)
                Text(detail).font(.subheadline).foregroundStyle(.muted)
            }
        }
        .tint(.leaf)
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
    }

    private var modelMenu: some View {
        Menu {
            Picker("Modelo", selection: Binding { chatGPT.model } set: { chatGPT.choose(model: $0) }) {
                Text("Automático").tag(String?.none)
                ForEach(chatGPT.models) { Text($0.name).tag(Optional($0.id)) }
            }
        } label: {
            HStack(spacing: 6) {
                Text(chatGPT.models.first { $0.id == chatGPT.model }?.name ?? chatGPT.model ?? "Automático")
                Image(systemName: "chevron.up.chevron.down").font(.footnote.weight(.semibold))
            }
            .foregroundStyle(.muted)
            .frame(minHeight: 44)
        }
    }

    private func leave() {
        Task {
            do {
                try await chatGPT.signOut()
                dismiss()
            } catch {
                failure = (error as? ChatGPTFailure)?.message
            }
        }
    }
}

/// Aparece uma vez, depois do primeiro login.
struct ChatGPTNotice: View {
    @Environment(ChatGPTSession.self) private var chatGPT

    var body: some View {
        FittedSheet {
            VStack(alignment: .leading, spacing: 14) {
                Image(systemName: "checkmark").font(.title2.weight(.bold)).foregroundStyle(.white)
                    .frame(width: 60, height: 60).background(Color.leaf, in: .circle)
                    .accessibilityHidden(true)
                Text("Você está usando seu plano do ChatGPT").display(.title).accessibilityAddTraits(.isHeader)
                Text("O que você pedir aqui conta no uso do plano. Dá para acompanhar e limitar nos ajustes do ChatGPT.")
                    .foregroundStyle(.muted)
                if let email = chatGPT.email {
                    VStack(alignment: .leading) {
                        Text("Conta").font(.subheadline).foregroundStyle(.muted)
                        Text(email).fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(Color.ground, in: .rect(cornerRadius: 22))
                    .accessibilityElement(children: .combine)
                }
                VStack(spacing: 6) {
                    Button("Entendi") { chatGPT.noticeSeen() }.display(.title3).buttonStyle(.pill(.filled))
                    Link("Gerenciar uso", destination: .chatGPTUsage)
                        .font(.callout.weight(.semibold)).buttonStyle(.pill(.plain, height: 44))
                }
            }
        }
    }
}
