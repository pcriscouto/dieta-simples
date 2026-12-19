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

/// A voz em pontos que correm da direita para a esquerda, como nos apps de ditado mais conhecidos: no silêncio, pontinhos;
/// com a voz, traços. Os pontos claros são o espaço que a fala ainda vai ocupar.
struct VoiceWave: View {
    let listener: Listener
    @State private var samples: [Double] = []

    /// Três pontos de traço e três de espaço.
    private static let dot: CGFloat = 3

    var body: some View {
        GeometryReader { proxy in
            let count = max(Int((proxy.size.width + Self.dot) / (Self.dot * 2)), 1)
            let recent = Array(samples.suffix(count))
            let empty = count - recent.count
            HStack(spacing: Self.dot) {
                ForEach(0..<count, id: \.self) { index in
                    let level = index < empty ? 0 : recent[index - empty]
                    Capsule().fill(index < empty ? Color.muted.opacity(0.3) : Color.ink.opacity(0.75))
                        .frame(width: Self.dot, height: Self.dot + min(level * 1.5, 1) * (proxy.size.height * 0.62 - Self.dot))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        }
        .task {
            while !Task.isCancelled {
                samples.append(listener.state == .listening ? listener.level : 0)
                if samples.count > 160 { samples.removeFirst(samples.count - 160) }
                try? await Task.sleep(for: .milliseconds(70))
            }
        }
        .animation(.linear(duration: 0.07), value: samples.count)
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
