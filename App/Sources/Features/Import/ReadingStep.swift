import ChatGPT
import DietExchange
import SwiftUI

/// O ChatGPT lendo: os pratos aparecem à medida que chegam.
struct ReadingStep: View {
    @Environment(ChatGPTSession.self) private var chatGPT
    @State private var work = DietWork()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// A leitura acabou: a caixa dos pratos se fecha antes da conferência.
    @State private var isClosing = false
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
            .scaleEffect(isClosing ? 0.7 : 1)
            .opacity(isClosing ? 0 : 1)
            .padding(18)
            .background(.white, in: .rect(cornerRadius: 22))
            // A tampa dobra pela borda de cima e cobre os pratos.
            .overlay {
                RoundedRectangle(cornerRadius: 22)
                    .fill(Color.soft)
                    .rotation3DEffect(.degrees(isClosing ? 0 : -90), axis: (x: 1, y: 0, z: 0), anchor: .top, perspective: 0.6)
                    .opacity(isClosing ? 1 : 0)
            }
            .scaleEffect(x: isClosing ? 0.96 : 1, y: isClosing ? 0.92 : 1, anchor: .top)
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
        .onChange(of: work.reading) { if let reading = work.reading { close(then: reading) } }
        // Uma parada no meio continua aqui mesmo; o resto volta para a tela anterior, com a explicação.
        .onChange(of: work.problem?.title) { if let problem = work.problem, !work.canContinue { onProblem(problem) } }
    }

    private func close(then reading: DietReading) {
        if reduceMotion { return onRead(reading) }
        withAnimation(.easeIn(duration: 0.32)) { isClosing = true } completion: { onRead(reading) }
    }
}
