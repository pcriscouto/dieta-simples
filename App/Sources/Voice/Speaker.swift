import AVFoundation
import DietExchange

/// Lê a resposta do ChatGPT em voz alta, frase por frase, sem esperar o fim dela.
@Observable
final class Speaker {
    private(set) var isSpeaking = false
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private let follower = Follower()
    @ObservationIgnored private var spoken = 0
    /// A pessoa interrompeu: o resto desta resposta fica só na tela.
    @ObservationIgnored private var isSilenced = false
    /// O que ainda não terminou de falar.
    @ObservationIgnored private var queue: [AVSpeechUtterance] = []
    @ObservationIgnored private var waiting: CheckedContinuation<Void, Never>?

    /// A voz padrão do iPhone em português ou uma melhor, se a pessoa tiver baixado.
    private static let voice: AVSpeechSynthesisVoice? = {
        let usual = AVSpeechSynthesisVoice(language: "pt-BR")
        let better = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "pt-BR" && !$0.voiceTraits.contains(.isNoveltyVoice) && $0.quality.rawValue > usual?.quality.rawValue ?? 0 }
        return better.max { $0.quality.rawValue < $1.quality.rawValue } ?? usual
    }()

    init() {
        follower.onEnd = { [weak self] in self?.ended($0) }
        synthesizer.delegate = follower
    }

    func begin() {
        silence()
        (spoken, isSilenced) = (0, false)
    }

    func feed(_ answer: String, isWhole: Bool = false) {
        guard !isSilenced, let next = VoicePrompt.next(in: answer, after: spoken, isWhole: isWhole) else { return }
        spoken = next.end
        guard !next.text.isEmpty else { return }
        let utterance = AVSpeechUtterance(string: next.text)
        utterance.voice = Self.voice
        queue.append(utterance)
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    /// Espera terminar de falar tudo o que entrou na fila.
    func finish() async {
        guard !queue.isEmpty else { return }
        await withTaskCancellationHandler {
            await withCheckedContinuation { waiting = $0 }
        } onCancel: {
            Task { @MainActor in silence() }
        }
    }

    func silence() {
        isSilenced = true
        synthesizer.stopSpeaking(at: .immediate)
        settle()
    }

    private func settle() {
        (queue, isSpeaking) = ([], false)
        waiting?.resume()
        waiting = nil
    }

    /// O aviso pode chegar depois de a fila recomeçar: só conta o que ainda está nela.
    private func ended(_ id: ObjectIdentifier) {
        guard let index = queue.firstIndex(where: { ObjectIdentifier($0) == id }) else { return }
        queue.remove(at: index)
        if queue.isEmpty { settle() }
    }
}

/// Avisa quando uma frase terminou ou foi cortada.
private nonisolated final class Follower: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    /// Definido uma vez, antes da primeira frase.
    var onEnd: (@MainActor @Sendable (ObjectIdentifier) -> Void)?

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { end(utterance) }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { end(utterance) }

    private func end(_ utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor [onEnd] in onEnd?(id) }
    }
}
