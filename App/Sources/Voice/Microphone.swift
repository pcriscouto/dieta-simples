import AVFoundation
import Speech

/// O som do microfone, já no formato da transcrição. Roda na thread de áudio, por isso fora da principal.
nonisolated final class Microphone: @unchecked Sendable {
    enum Failure: Error { case unavailable }

    private let engine = AVAudioEngine()
    private var observer: (any NSObjectProtocol)?

    /// - Parameters:
    ///   - cancelsEcho: tira do som o que o próprio iPhone está tocando, para a pessoa poder falar por cima.
    ///   - onLevel: o volume da voz, de 0 a 1.
    func start(_ format: AVAudioFormat, to input: AsyncStream<AnalyzerInput>.Continuation, cancelsEcho: Bool = false, onLevel: @escaping @Sendable (Double) -> Void) throws {
        if cancelsEcho, (try? engine.inputNode.setVoiceProcessingEnabled(true)) != nil {
            // Sem isto, a voz que lê a resposta ficaria baixa.
            engine.inputNode.voiceProcessingOtherAudioDuckingConfiguration = .init(enableAdvancedDucking: false, duckingLevel: .min)
        }
        try open(format, input, onLevel)
        // Ao pôr ou tirar um fone, o iOS para o motor e o formato muda: abre de novo com o microfone da vez.
        observer = NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            guard let self, self.observer != nil, !self.engine.isRunning else { return }
            self.engine.inputNode.removeTap(onBus: 0)
            try? self.open(format, input, onLevel)
        }
    }

    private func open(_ format: AVAudioFormat, _ input: AsyncStream<AnalyzerInput>.Continuation, _ onLevel: @escaping @Sendable (Double) -> Void) throws {
        let node = engine.inputNode
        guard node.outputFormat(forBus: 0).sampleRate > 0 else { throw Failure.unavailable }
        // Só a thread de áudio usa.
        nonisolated(unsafe) var converter: AVAudioConverter?
        // Sem dizer o formato: se ele mudar entre a pergunta e a instalação, o iOS derruba o app.
        node.installTap(onBus: 0, bufferSize: 2048, format: nil) { buffer, _ in
            onLevel(Self.level(of: buffer))
            if converter?.inputFormat != buffer.format {
                converter = AVAudioConverter(from: buffer.format, to: format)
                converter?.primeMethod = .none
                // Com o cancelamento de eco podem vir vários canais; a voz está no primeiro.
                if buffer.format.channelCount > 1 { converter?.channelMap = [0] }
            }
            if let converter, let ready = Self.convert(buffer, with: converter, to: format) { input.yield(AnalyzerInput(buffer: ready)) }
        }
        engine.prepare()
        try engine.start()
    }

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }

    static func convert(_ buffer: AVAudioPCMBuffer, with converter: AVAudioConverter, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount((Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate).rounded(.up)) + 16
        guard let ready = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else { return nil }
        nonisolated(unsafe) var pending: AVAudioPCMBuffer? = buffer
        let status = converter.convert(to: ready, error: nil) { _, state in
            defer { pending = nil }
            state.pointee = pending == nil ? .noDataNow : .haveData
            return pending
        }
        return status == .error || ready.frameLength == 0 ? nil : ready
    }

    private static func level(of buffer: AVAudioPCMBuffer) -> Double {
        guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return 0 }
        var sum: Float = 0
        for index in 0..<Int(buffer.frameLength) { sum += samples[index] * samples[index] }
        let decibels = 10 * log10(max(Double(sum) / Double(buffer.frameLength), 1e-9))
        // Uma sala quieta fica perto de -50 dB; a voz perto do aparelho, de -15 dB.
        return min(max((decibels + 50) / 35, 0), 1)
    }
}
