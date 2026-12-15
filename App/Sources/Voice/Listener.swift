import AVFoundation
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
    @ObservationIgnored private var finishing: (() -> Void)?

    /// O silêncio que encerra a fala. Quem lista o que comeu para um pouco para lembrar.
    private static let pause = Duration.seconds(2.2)
    /// Sem dizer nada, para de ouvir.
    private static let patience = Duration.seconds(10)

    /// Ouve até a pessoa parar de falar ou tocar em "Pronto". Cancelar a tarefa desliga o microfone.
    /// - Returns: o que foi dito; vazio se não houve fala.
    func listen() async throws -> String {
        // Quem cancelou e tocou de novo espera a escuta anterior se desfazer.
        while state != .idle { try await Task.sleep(for: .milliseconds(30)) }
        (state, text, level) = (.preparing, "", 0)
        defer { (state, level, finishing) = (.idle, 0, nil) }
        do { return try await transcribe() } catch let failure as Failure { throw failure } catch is CancellationError {
            throw CancellationError()
        } catch { throw Failure.unavailable }
    }

    func finish() { finishing?() }

    private func transcribe() async throws -> String {
        let rehearsal = Launch.speech
        if rehearsal == nil { guard await AVAudioApplication.requestRecordPermission() else { throw Failure.denied } }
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
        do { return try await hear(analyzer, transcriber, format, rehearsal) } catch {
            await analyzer.cancelAndFinishNow()
            throw error
        }
    }

    private func hear(
        _ analyzer: SpeechAnalyzer, _ transcriber: SpeechTranscriber, _ format: AVAudioFormat, _ rehearsal: String?
    ) async throws -> String {
        let (input, feed) = AsyncStream.makeStream(of: AnalyzerInput.self)
        defer { feed.finish() }
        try await analyzer.start(inputSequence: input)
        try Task.checkCancellation()

        try VoiceAudio.start()
        let microphone = rehearsal == nil ? Microphone() : nil
        defer { microphone?.stop() }
        if let rehearsal { Task { await VoiceRehearsal.speak(rehearsal, format, to: feed) } }
        try microphone?.start(format, to: feed) { [weak self] level in
            Task { @MainActor in
                guard let self, self.state == .listening else { return }
                self.level = self.level * 0.6 + level * 0.4
            }
        }
        state = .listening

        let (ends, end) = AsyncStream.makeStream(of: Void.self)
        finishing = { end.finish() }
        let reading = Task { try await read(transcriber) }
        let clock = Task { await waitForSilence(); end.finish() }
        // Uma ligação ou outro app que pegue o microfone encerra a fala com o que já foi dito.
        let interruption = Task {
            for await _ in NotificationCenter.default.notifications(named: AVAudioSession.interruptionNotification).map({ _ in () }) { end.finish() }
        }
        defer { for task in [clock, interruption] { task.cancel() } }
        for await _ in ends {}
        microphone?.stop()
        feed.finish()
        guard !Task.isCancelled else {
            reading.cancel()
            throw CancellationError()
        }
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        try await reading.value
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// O trecho que ainda pode mudar vem junto, para a pessoa se ver sendo ouvida.
    private func read(_ transcriber: SpeechTranscriber) async throws {
        var settled = ""
        for try await result in transcriber.results {
            let heard = String(result.text.characters)
            if result.isFinal { settled += heard }
            text = result.isFinal ? settled : settled + heard
        }
    }

    private func waitForSilence() async {
        var last = text
        var since = ContinuousClock.now
        while (try? await Task.sleep(for: .milliseconds(150))) != nil {
            // Só palavras contam: com o volume, uma sala barulhenta nunca deixaria terminar.
            if text != last { (last, since) = (text, .now) }
            if since.duration(to: .now) > (text.isEmpty ? Self.patience : Self.pause) { return }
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
