import AVFoundation
import DietExchange

/// Lê a resposta do ChatGPT em voz alta, frase por frase, sem esperar o fim dela.
@Observable
final class Speaker {
    private(set) var isSpeaking = false
    /// Quantas palavras já foram lidas desde `begin`.
    private(set) var wordsRead = 0
    /// O que está na voz agora ou acabou de sair dela: ainda pode voltar pelo microfone.
    var echo: String? { isSpeaking || ended.map { $0.duration(to: .now) < .milliseconds(700) } == true ? said : nil }
    @ObservationIgnored private var said = ""
    @ObservationIgnored private var ended: ContinuousClock.Instant?
    /// As palavras das frases que já terminaram.
    @ObservationIgnored private var settled = 0
    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private let follower = Follower()
    @ObservationIgnored private var spoken = 0
    /// A pessoa interrompeu: o resto desta resposta fica só na tela.
    @ObservationIgnored private var isSilenced = false
    /// O que ainda não terminou de falar.
    @ObservationIgnored private var queue: [AVSpeechUtterance] = []

    /// A voz padrão do iPhone em português ou uma melhor, se a pessoa tiver baixado.
    private static let voice: AVSpeechSynthesisVoice? = {
        let usual = AVSpeechSynthesisVoice(language: "pt-BR")
        let better = AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "pt-BR" && !$0.voiceTraits.contains(.isNoveltyVoice) && $0.quality.rawValue > usual?.quality.rawValue ?? 0 }
        return better.max { $0.quality.rawValue < $1.quality.rawValue } ?? usual
    }()

    init() {
        follower.onWord = { [weak self] id, word in
            guard let self, self.queue.first.map(ObjectIdentifier.init) == id else { return }
            self.wordsRead = self.settled + word
        }
        follower.onEnd = { [weak self] in self?.ended($0) }
        synthesizer.delegate = follower
    }

    func begin() {
        silence()
        (spoken, isSilenced, wordsRead, settled, said, ended) = (0, false, 0, 0, "", nil)
    }

    func feed(_ answer: String, isWhole: Bool = false) {
        guard !isSilenced, let next = VoicePrompt.next(in: answer, after: spoken, isWhole: isWhole) else { return }
        spoken = next.end
        guard !next.text.isEmpty else { return }
        let utterance = AVSpeechUtterance(string: next.text)
        utterance.voice = Self.voice
        queue.append(utterance)
        said += " " + next.text
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    func silence() {
        isSilenced = true
        synthesizer.stopSpeaking(at: .immediate)
        settle()
    }

    private func settle() {
        if isSpeaking { ended = .now }
        (queue, isSpeaking) = ([], false)
    }

    /// O aviso pode chegar depois de a fila recomeçar: só conta o que ainda está nela.
    private func ended(_ id: ObjectIdentifier) {
        guard let index = queue.firstIndex(where: { ObjectIdentifier($0) == id }) else { return }
        settled += Follower.words(queue.remove(at: index).speechString)
        wordsRead = max(wordsRead, settled)
        if queue.isEmpty { settle() }
    }
}

/// Avisa quando uma frase terminou ou foi cortada.
private nonisolated final class Follower: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    /// Definido uma vez, antes da primeira frase.
    var onEnd: (@MainActor @Sendable (ObjectIdentifier) -> Void)?
    /// A frase e quantas palavras dela já começaram.
    var onWord: (@MainActor @Sendable (ObjectIdentifier, Int) -> Void)?

    static func words(_ text: String) -> Int { text.split(whereSeparator: \.isWhitespace).count }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, willSpeakRangeOfSpeechString range: NSRange, utterance: AVSpeechUtterance) {
        let count = Self.words((utterance.speechString as NSString).substring(to: NSMaxRange(range)))
        let id = ObjectIdentifier(utterance)
        Task { @MainActor [onWord] in onWord?(id, count) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { end(utterance) }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { end(utterance) }

    private func end(_ utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor [onEnd] in onEnd?(id) }
    }
}
