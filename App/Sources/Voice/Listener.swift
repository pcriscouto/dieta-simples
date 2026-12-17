import AVFoundation
import DietExchange
import Speech

/// Ouve a pessoa e escreve o que ela diz, tudo no iPhone: o som não é gravado nem sai daqui.
@Observable
final class Listener {
    enum State { case idle, preparing, listening }

    enum Failure: Error {
        case denied, unavailable

        var message: String {
            switch self {
            case .denied: "Libere o microfone nos Ajustes para falar com o ChatGPT."
            case .unavailable: "Não consegui ouvir agora. Tente de novo ou escreva."
            }
        }
    }

    private(set) var state = State.idle
    /// O que foi dito até agora.
    private(set) var text = ""
    /// O volume da voz, de 0 a 1.
    private(set) var level = 0.0
    /// Quanto falta do silêncio que encerra a fala, de 1 a 0. `nil` enquanto a pessoa fala.
    private(set) var remaining: Double?
    @ObservationIgnored private var finishing: (() -> Void)?

    /// O silêncio que encerra a fala.
    private static let pause = Duration.seconds(1.8)
    /// Quando a frase para no "e", a pessoa está lembrando do resto.
    private static let longPause = Duration.seconds(5)
    /// O anel só aparece quando o silêncio já é uma pausa.
    private static let breath = Duration.milliseconds(500)
    /// Sem dizer nada, para de ouvir.
    private static let patience = Duration.seconds(10)

    /// Ouve até a pessoa parar de falar ou tocar em "Pronto". Cancelar a tarefa desliga o microfone.
    /// - Parameter isBusy: o app ainda pensa, e o silêncio da pessoa não conta.
    /// - Returns: o que foi dito; vazio se não houve fala.
    func listen(while isBusy: @escaping () -> Bool = { false }) async throws -> String {
        // Quem cancelou e tocou de novo espera a escuta anterior se desfazer.
        while state != .idle { try await Task.sleep(for: .milliseconds(30)) }
        (state, text, level, remaining) = (.preparing, "", 0, nil)
        defer { (state, level, remaining, finishing) = (.idle, 0, nil, nil) }
        do { return try await transcribe(isBusy) } catch let failure as Failure { throw failure } catch is CancellationError {
            throw CancellationError()
        } catch { throw Failure.unavailable }
    }

    func finish() { finishing?() }

    private func transcribe(_ isBusy: @escaping () -> Bool) async throws -> String {
        #if DEBUG
            if let line = VoiceRehearsal.next() { return try await rehearse(line, isBusy) }
        #endif
        guard await AVAudioApplication.requestRecordPermission() else { throw Failure.denied }
        guard let locale = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "pt_BR")) else {
            throw Failure.unavailable
        }
        let transcriber = SpeechTranscriber(locale: locale, preset: .progressiveTranscription)
        // Na primeira vez, o iOS baixa o português.
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
        guard let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber]) else { throw Failure.unavailable }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        do { return try await hear(analyzer, transcriber, format, isBusy) } catch {
            await analyzer.cancelAndFinishNow()
            throw error
        }
    }

    private func hear(
        _ analyzer: SpeechAnalyzer, _ transcriber: SpeechTranscriber, _ format: AVAudioFormat, _ isBusy: @escaping () -> Bool
    ) async throws -> String {
        let (input, feed) = AsyncStream.makeStream(of: AnalyzerInput.self)
        defer { feed.finish() }
        try await analyzer.start(inputSequence: input)
        try Task.checkCancellation()

        try VoiceAudio.start()
        let microphone = Microphone()
        defer { microphone.stop() }
        try microphone.start(format, to: feed) { [weak self] level in
            Task { @MainActor in
                guard let self, self.state == .listening else { return }
                self.level = self.level * 0.6 + level * 0.4
            }
        }
        state = .listening

        let (ends, end) = AsyncStream.makeStream(of: Void.self)
        finishing = { end.finish() }
        let reading = Task { try await read(transcriber) }
        let clock = Task { await waitForSilence(isBusy); end.finish() }
        // Uma ligação ou outro app que pegue o microfone encerra a fala com o que já foi dito.
        let interruption = Task {
            for await _ in NotificationCenter.default.notifications(named: AVAudioSession.interruptionNotification).map({ _ in () }) { end.finish() }
        }
        defer { for task in [clock, interruption] { task.cancel() } }
        for await _ in ends {}
        microphone.stop()
        feed.finish()
        guard !Task.isCancelled else {
            reading.cancel()
            throw CancellationError()
        }
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        try await reading.value
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    #if DEBUG
        /// Um teste: a fala chega palavra por palavra, sem microfone nem reconhecimento, que o simulador não tem.
        private func rehearse(_ line: String, _ isBusy: @escaping () -> Bool) async throws -> String {
            state = .listening
            let (ends, end) = AsyncStream.makeStream(of: Void.self)
            finishing = { end.finish() }
            let voice = Task {
                while isBusy() { try await Task.sleep(for: .milliseconds(100)) }
                for word in line.split(separator: " ") {
                    try await Task.sleep(for: .milliseconds(350))
                    text += text.isEmpty ? String(word) : " \(word)"
                    level = .random(in: 0.3...0.9)
                }
                level = 0
            }
            let clock = Task { await waitForSilence(isBusy); end.finish() }
            defer {
                voice.cancel()
                clock.cancel()
            }
            for await _ in ends {}
            try Task.checkCancellation()
            return text
        }
    #endif

    /// O trecho que ainda pode mudar vem junto, para a pessoa se ver sendo ouvida.
    private func read(_ transcriber: SpeechTranscriber) async throws {
        var settled = ""
        for try await result in transcriber.results {
            let heard = String(result.text.characters)
            if result.isFinal { settled += heard }
            text = result.isFinal ? settled : settled + heard
        }
    }

    private func waitForSilence(_ isBusy: @escaping () -> Bool) async {
        var last = text
        var since = ContinuousClock.now
        while (try? await Task.sleep(for: .milliseconds(60))) != nil {
            // Só palavras contam: com o volume, uma sala barulhenta nunca deixaria terminar.
            if text != last { (last, since) = (text, .now) }
            if text.isEmpty, isBusy() { since = .now }
            let quiet = since.duration(to: .now)
            let limit = text.isEmpty ? Self.patience : VoicePrompt.isUnfinished(text) ? Self.longPause : Self.pause
            if quiet > limit { return }
            remaining = text.isEmpty || quiet < Self.breath ? nil : 1 - (quiet - Self.breath) / (limit - Self.breath)
        }
    }
}

/// O som do app: baixa a música dos outros apps enquanto a conversa acontece e devolve depois.
enum VoiceAudio {
    static func start() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP, .duckOthers])
        try session.setActive(true)
    }

    static func stop() { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
}
