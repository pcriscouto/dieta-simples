import DietApplication
import DietDomain
import DietExchange
import SwiftUI

/// Pedir a dieta à IA, trazer a resposta e conferir antes de usar.
struct ImportView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var review: Diet?
    @State private var failure: DietImporter.Failure?
    @State private var isReplacing = false
    let onUse: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.title3.weight(.semibold)).frame(width: 44, height: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.leading, 12)
            .accessibilityLabel("Fechar")
            if let review {
                ReviewStep(
                    diet: review,
                    onUse: { if model.diet == nil { use(review) } else { isReplacing = true } },
                    onBack: { withAnimation { self.review = nil } }
                )
                .alert("Trocar a dieta atual?", isPresented: $isReplacing) {
                    Button("Trocar") { use(review) }
                    Button("Cancelar", role: .cancel) {}
                } message: {
                    Text(replacementNote(review))
                }
            } else {
                RequestStep(
                    current: model.diet, failure: failure, onAnswer: read,
                    onRestore: model.diary.previousDiet.map { previous in { withAnimation { review = previous } } })
            }
        }
        .background(Color.ground)
        .foregroundStyle(.ink)
    }

    private func use(_ diet: Diet) {
        model.edit("trocou a dieta") { $0.use(diet, today: $1) }
        onUse()
        dismiss()
    }

    private func replacementNote(_ diet: Diet) -> String {
        let lost = model.preview { $0.use(diet, today: $1) }
        return "A atual fica guardada, e dá para voltar a ela em Importar. Seu histórico continua."
            + (lost.isEmpty ? "" : " A nova não tem \(lost.joinedInPortuguese), que você marcou hoje.")
    }

    private func read(_ answer: String) {
        withAnimation {
            do throws(DietImporter.Failure) {
                review = try DietImporter.read(answer)
                failure = nil
            } catch {
                failure = error
            }
        }
    }
}

/// O corpo rolável e os botões fixos de cada etapa.
struct ImportStep<Content: View, Actions: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(title).display(.largeTitle).accessibilityAddTraits(.isHeader)
                content
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 6) { actions }
                .display(.title3)
                .padding(.horizontal, 24)
                .padding(.top, 10)
                .background(Color.ground)
        }
    }
}
