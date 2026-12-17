import ChatGPT
import DietExchange
import SwiftUI

/// O ChatGPT lendo: os pratos aparecem à medida que chegam.
struct ReadingStep: View {
    @Environment(ChatGPTSession.self) private var chatGPT
    @State private var work = DietWork()
    let source: DietSource
    let onRead: (DietReading) -> Void
    let onProblem: (ChatGPTProblem) -> Void
    let onCancel: () -> Void

    var body: some View {
        ImportStep(title: source.heading) {
            Label(source.title, systemImage: source.symbol).lineLimit(2).foregroundStyle(.muted)
            VStack(alignment: .leading, spacing: 16) {
                if source.before == nil, work.progress.plans.isEmpty {
                    HStack(spacing: 12) {
                        LivingDot(size: 52)
                        Text(work.progress.foods > 1 ? work.count : source.opening).display(.headline).contentTransition(.numericText())
                    }
                } else {
                    DietPlates(before: source.before, progress: work.progress, isRunning: true)
                    DietCount(work: work)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(.white, in: .rect(cornerRadius: 22))
            .animation(.snappy, value: work.progress)
            if !work.isContinued {
                Text("Pode levar alguns minutos. Deixe o app aberto até terminar.").font(.subheadline).foregroundStyle(.muted)
            }
        } actions: {
            if let problem = work.problem {
                ProblemCard(problem: problem)
                Button("Continuar") { work.resume(with: chatGPT) }.buttonStyle(.pill(.filled))
            }
            Button("Cancelar", action: onCancel).buttonStyle(.pill(.soft))
        }
        .task { work.start(source, with: chatGPT) }
        .onDisappear { work.cancel() }
        .onChange(of: work.reading) { if let reading = work.reading { onRead(reading) } }
        // Uma parada no meio continua aqui mesmo; o resto volta para a tela anterior, com a explicação.
        .onChange(of: work.problem?.title) { if let problem = work.problem, !work.canContinue { onProblem(problem) } }
    }
}
