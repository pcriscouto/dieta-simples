import DietApplication
import SwiftUI

/// Uma captura por toque. O único destino da transcrição é o rascunho.
@Observable
final class ChatDictation {
    private(set) var listener: Listener?
    private(set) var reviewing = false
    private(set) var finishing = false
    var failure: Listener.Failure?
    private var draft = DictationDraft("")
    @ObservationIgnored private var capture: Task<Void, Never>?

    var active: Bool { listener != nil }
    var preview: String { draft.inserting(listener?.text ?? "") }

    func begin(_ text: Binding<String>, selection: TextSelection?) {
        guard !active else { return }
        var range: Range<String.Index>?
        if case .selection(let selected) = selection?.indices { range = selected }
        draft = DictationDraft(text.wrappedValue, selection: range)
        let input = Listener()
        listener = input
        failure = nil
        capture = Task { [weak self] in
            do {
                _ = try await input.listen(dictating: true)
            } catch {
                guard !Task.isCancelled, self?.listener === input else { return }
                self?.failure = error as? Listener.Failure ?? .unavailable
            }
            guard !Task.isCancelled, self?.listener === input else { return }
            self?.keep(text)
        }
    }

    func finish() {
        guard let listener, listener.state == .listening, !finishing else { return }
        finishing = true
        listener.finish()
    }

    /// Em interrupções, preserva também a última hipótese disponível.
    func keep(_ text: Binding<String>) {
        guard active else { return }
        let result = preview
        if text.wrappedValue == draft.original, result != draft.original {
            reviewing = true
            text.wrappedValue = result
        }
        cancel()
    }

    func cancel() {
        capture?.cancel()
        capture = nil
        listener = nil
        finishing = false
        draft = DictationDraft("")
    }

    func resumeReview() {
        if !active { reviewing = true }
    }

    func reset() {
        cancel()
        reviewing = false
        failure = nil
    }
}

extension Listener {
    /// A força da voz para a tela, de 0 a 1. Apaga-se devagar no silêncio que vai encerrar o ditado.
    fileprivate var presence: Double {
        guard state == .listening else { return 0 }
        return (0.3 + level * 0.7) * (0.25 + 0.75 * (remaining ?? 1))
    }
}

/// A luz em volta do campo enquanto ele ouve: as cores da comida, mais vivas com a voz.
struct VoiceGlow: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let listener: Listener

    private static let colors: [Color] = [.saffron, .tomato, .beet, .saffron, .avocado, .leaf, .avocado, .saffron]

    var body: some View {
        let voice = listener.presence
        TimelineView(.animation(paused: reduceMotion)) { context in
            let time = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            let light = AngularGradient(colors: Self.colors, center: .center, angle: .degrees(time * 80))
            ZStack {
                RoundedRectangle(cornerRadius: 34).fill(light).padding(-5 - voice * 5)
                    .blur(radius: 14).opacity(voice * 0.75)
                RoundedRectangle(cornerRadius: 29).fill(light).padding(-2)
                    .blur(radius: 0.8).opacity(0.25 + voice * 0.65)
            }
        }
        .animation(.spring(duration: 0.35), value: voice)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A voz em cinco traços, no lugar do microfone.
struct VoiceBars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let listener: Listener

    var body: some View {
        let voice = listener.presence
        TimelineView(.animation(paused: reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)
            HStack(spacing: 3) {
                ForEach(0..<5, id: \.self) { bar in
                    let sway = reduceMotion ? 0.6 : 0.55 + 0.45 * sin(time * 7 + Double(bar) * 1.7)
                    Capsule().frame(width: 3, height: 4 + voice * sway * [12, 18, 22, 18, 12][bar])
                }
            }
        }
        .foregroundStyle(.leaf)
        .animation(.spring(duration: 0.25), value: voice)
        .accessibilityElement()
        .accessibilityLabel(listener.state == .listening ? "Transcrevendo" : "Preparando")
    }
}

/// Os pratos da abertura escutam junto: crescem um pouco com a voz e soltam ondas de cor.
struct VoicePulse: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let listener: Listener?
    var waves = false

    func body(content: Content) -> some View {
        let voice = reduceMotion ? 0 : listener?.level ?? 0
        content
            .background {
                if waves {
                    ForEach(1..<4) { ring in
                        Circle().fill(Swirl.colors[ring]).opacity(0.2 * voice).scaleEffect(1 + voice * 0.15 * Double(ring))
                    }
                }
            }
            .scaleEffect(1 + voice * 0.06)
            .animation(.spring(duration: 0.3), value: voice)
    }
}
