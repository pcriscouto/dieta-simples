import SwiftUI

/// O prato vivo ouvindo: cresce com a voz e solta ondas. Parado, respira.
struct VoiceOrb: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let size: CGFloat
    /// O volume da voz, de 0 a 1.
    let level: Double
    /// Sem um volume para seguir, como ao pensar ou falar, pulsa sozinho.
    var isPulsing = false

    var body: some View {
        TimelineView(.animation(paused: reduceMotion || !isPulsing)) { context in
            let beat = isPulsing && !reduceMotion ? 0.5 + 0.5 * sin(context.date.timeIntervalSinceReferenceDate * 5) : 0
            orb(max(level, beat * 0.5))
        }
        .frame(width: size * 1.5, height: size * 1.5)
        .accessibilityHidden(true)
    }

    private func orb(_ level: Double) -> some View {
        ZStack {
            ForEach(1..<4) { ring in
                Circle().fill(Swirl.colors[ring]).opacity(0.16 * level)
                    .frame(width: size, height: size)
                    .scaleEffect(1 + level * 0.16 * Double(ring))
            }
            Swirl()
                .padding(size * 0.08)
                .background(.white, in: .circle)
                .frame(width: size, height: size)
                .shadow(color: .ink.opacity(0.16), radius: size * 0.1, y: size * 0.05)
                .scaleEffect(1 + level * 0.1)
        }
        .animation(.spring(duration: 0.25), value: self.level)
    }
}

/// O tempo que falta para a fala ser enviada. Voltar a falar enche o anel.
struct SilenceRing: View {
    /// De 1 a 0. `nil` some.
    let remaining: Double?

    var body: some View {
        ZStack {
            Circle().stroke(Color.soft, lineWidth: 5)
            Circle().trim(from: 0, to: remaining ?? 1).stroke(Color.leaf, style: StrokeStyle(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(-90))
        }
        .opacity(remaining == nil ? 0 : 1)
        .animation(.linear(duration: 0.08), value: remaining)
        .accessibilityHidden(true)
    }
}

/// O botão que começa a ouvir.
struct MicButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "mic.fill").font(.title3).foregroundStyle(.leaf).frame(width: 44, height: 44).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Falar")
    }
}

extension View {
    /// O que impediu de ouvir, com o caminho dos Ajustes quando falta a permissão.
    func voiceProblem(_ problem: Binding<Listener.Failure?>) -> some View { modifier(VoiceProblem(problem: problem)) }
}

private struct VoiceProblem: ViewModifier {
    @Environment(\.openURL) private var openURL
    @Binding var problem: Listener.Failure?

    func body(content: Content) -> some View {
        content.alert("Não consegui ouvir", isPresented: Binding { problem != nil } set: { if !$0 { problem = nil } }, presenting: problem) {
            if case .denied = $0 {
                Button("Abrir Ajustes") { if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) } }
                Button("Agora não", role: .cancel) {}
            } else {
                Button("Entendi") {}
            }
        } message: {
            Text($0.message)
        }
    }
}
