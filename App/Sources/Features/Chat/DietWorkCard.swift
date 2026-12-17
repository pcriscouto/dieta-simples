import DietApplication
import DietDomain
import SwiftUI

/// Uma mudança maior: a dieta de agora em pratos, que vão virando os da nova. A pessoa confere antes de usar.
struct DietWorkCard: View {
    let request: String
    let diet: Diet
    /// `nil` antes de começar.
    let work: DietWork?
    /// Só uma dieta é feita por vez.
    let isBusy: Bool
    let onStart: () -> Void
    let onResume: () -> Void
    let onCancel: () -> Void
    let onOpen: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(request).display(.headline)
            DietPlates(
                before: work?.before ?? diet, progress: work?.progress ?? .init(), result: result, isRunning: work?.isRunning ?? false, isWaiting: work == nil)
            switch work?.stage {
            case nil, .idle:
                Button("Montar a dieta nova", action: onStart).display(.headline).buttonStyle(.pill(isBusy ? .soft : .filled, height: 50)).disabled(isBusy)
                Text("Envia a dieta inteira, com as vitaminas. Você confere antes de usar.")
                    .font(.footnote).foregroundStyle(.muted).multilineTextAlignment(.center).frame(maxWidth: .infinity)
            case .running:
                count
                Button("Cancelar", action: onCancel).font(.body.weight(.semibold)).buttonStyle(.pill(.soft, height: 50))
            case .failed(let problem):
                count
                if problem.isLimit || !problem.canRetry {
                    ForEach(problem.messages, id: \.self) { Text($0).font(.subheadline).foregroundStyle(.muted) }
                }
                if problem.isLimit { Link("Gerenciar uso", destination: .chatGPTUsage).font(.body.weight(.semibold)).buttonStyle(.pill(.soft, height: 50)) }
                Button(work?.canContinue == true ? "Continuar" : "Tentar de novo", action: onResume).display(.headline).buttonStyle(.pill(.filled, height: 50))
            case .ready:
                count
                Button("Ver a dieta nova", action: onOpen).display(.headline).buttonStyle(.pill(.filled, height: 50))
            case .used:
                HStack(spacing: 10) {
                    Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(.leaf)
                    Text("Em uso").fontWeight(.semibold)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 50)
                .background(.soft, in: .capsule)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16)
        .background(.white, in: .rect(cornerRadius: 22))
        .sensoryFeedback(.success, trigger: work?.reading != nil) { _, isReady in isReady }
    }

    private var result: Diet? {
        guard let work else { return nil }
        if case .used = work.stage { return work.used }
        return work.reading?.diet
    }

    @ViewBuilder private var count: some View { if let work { DietCount(work: work) } }
}

/// O andamento da dieta nova em cima do menu, enquanto a pessoa usa outra aba.
private struct WorkPill: ViewModifier {
    let work: DietWork
    let onOpen: () -> Void

    private var isVisible: Bool { work.isRunning || work.reading != nil || work.problem != nil }

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 8) {
                if isVisible {
                    Button(action: onOpen) {
                        HStack(spacing: 12) {
                            dial.frame(width: 42, height: 42)
                            Text(work.source?.title ?? "").display(.headline).lineLimit(1)
                            Spacer(minLength: 8)
                            Text(detail).font(.subheadline).foregroundStyle(.muted).monospacedDigit().contentTransition(.numericText()).fixedSize()
                        }
                        .padding(.leading, 6)
                        .padding(.trailing, 18)
                        .frame(height: 54)
                        .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.tint(.white.opacity(0.75)).interactive(), in: .capsule)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.4), value: isVisible)
            .animation(.snappy, value: detail)
    }

    private var detail: String { work.reading != nil ? "Pronta" : work.problem != nil ? "Parou" : work.count }

    private var dial: some View {
        ZStack {
            Circle().stroke(Color.soft, lineWidth: 3)
            Circle().trim(from: 0, to: work.share ?? 0).stroke(Color.leaf, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
            if work.reading != nil {
                Image(systemName: "checkmark").fontWeight(.heavy).foregroundStyle(.leaf).transition(.scale)
            } else if work.problem != nil {
                Image(systemName: "pause.fill").font(.footnote).foregroundStyle(.muted)
            } else {
                Swirl(speed: 1.8).padding(5)
            }
        }
        .padding(1.5)
    }
}

extension View {
    func dietWork(_ work: DietWork, onOpen: @escaping () -> Void) -> some View { modifier(WorkPill(work: work, onOpen: onOpen)) }
}
