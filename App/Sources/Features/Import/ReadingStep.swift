import ChatGPT
import DietApplication
import DietDomain
import DietExchange
import SwiftUI

/// O ChatGPT lendo: as refeições aparecem à medida que chegam.
struct ReadingStep: View {
    @Environment(ChatGPTSession.self) private var chatGPT
    @State private var progress = DietProgress()
    @State private var isCorrecting = false
    let source: DietSource
    let onRead: (DietReading) -> Void
    let onProblem: (ChatGPTProblem) -> Void
    let onCancel: () -> Void

    var body: some View {
        ImportStep(title: source.heading) {
            Label(source.title, systemImage: source.symbol).lineLimit(2).foregroundStyle(.muted)
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    if progress.meals.last?.dish != nil || progress.meals.isEmpty { LivingDot(size: 52) }
                    Text(stage).display(.headline)
                }
                ForEach(Array(progress.meals.enumerated()), id: \.offset) { _, meal in MealRow(meal: meal) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(.white, in: .rect(cornerRadius: 22))
            .animation(.snappy, value: progress)
            Text("Pode levar alguns minutos. Deixe o app aberto até terminar.").font(.subheadline).foregroundStyle(.muted)
        } actions: {
            Button("Cancelar", action: onCancel).buttonStyle(.pill(.soft))
        }
        .task { await LongWork.run(keepsScreenOn: true, read) }
    }

    private var stage: String {
        if isCorrecting { return "Ajustando os detalhes" }
        if let plan = progress.plan { return plan }
        return progress.foods > 0 ? "Alimentos: \(progress.foods)" : source.opening
    }

    private func read() async {
        do {
            let reading = try await DietReading.read { correction in
                isCorrecting = correction != nil
                if correction != nil { progress = DietProgress() }
                var shown = 0
                // A correção leva a dieta já lida, sem mandar o PDF ou as fotos de novo.
                return try await chatGPT.respond(
                    instructions: source.instructions, input: correction.map { [.text($0)] } ?? source.input
                ) { text in
                    guard text.utf8.count - shown > 300 else { return }
                    shown = text.utf8.count
                    progress = DietProgress(text)
                }
            }
            guard !Task.isCancelled else { return }
            onRead(reading)
        } catch {
            // Cancelar fecha esta tela, então não há o que explicar.
            guard !Task.isCancelled else { return }
            onProblem(ChatGPTProblem(error))
        }
    }
}

private struct MealRow: View {
    let meal: DietProgress.Meal

    var body: some View {
        HStack(spacing: 14) {
            Group {
                if let dish = meal.dish {
                    Plate(dish: MealOption(name: dish, items: []))
                } else {
                    LivingDot(size: 52)
                }
            }
            .frame(width: 52, height: 52)
            VStack(alignment: .leading, spacing: 1) {
                Text("\(meal.name), \(meal.time)").font(.subheadline.weight(.semibold)).foregroundStyle(.leaf)
                if let dish = meal.dish { Text(dish).display(.headline) }
            }
            Spacer(minLength: 4)
            if meal.dish != nil { Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(.leaf) }
        }
        .accessibilityElement(children: .combine)
        .transition(.opacity)
    }
}
