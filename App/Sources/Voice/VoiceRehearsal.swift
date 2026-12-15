import AVFoundation
import Speech

/// Nos testes, a voz do próprio iPhone faz o papel da pessoa: a transcrição é a de verdade, só o microfone fica de fora.
enum VoiceRehearsal {
    static func speak(_ text: String, _ format: AVAudioFormat, to feed: AsyncStream<AnalyzerInput>.Continuation) async {
        #if DEBUG
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = AVSpeechSynthesisVoice(language: "pt-BR")
            let synthesizer = AVSpeechSynthesizer()
            let reader = Reader(format: format, feed: feed)
            await withCheckedContinuation { continuation in
                reader.done = { continuation.resume() }
                synthesizer.write(utterance) { reader.take($0) }
            }
            // Sem som no fim, o último trecho não se fecha.
            if let silence = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(format.sampleRate)) {
                silence.frameLength = silence.frameCapacity
                feed.yield(AnalyzerInput(buffer: silence))
            }
            _ = synthesizer
        #endif
    }

    #if DEBUG
        private nonisolated final class Reader: @unchecked Sendable {
            let format: AVAudioFormat
            let feed: AsyncStream<AnalyzerInput>.Continuation
            var done: (() -> Void)?
            private var converter: AVAudioConverter?

            init(format: AVAudioFormat, feed: AsyncStream<AnalyzerInput>.Continuation) { (self.format, self.feed) = (format, feed) }

            func take(_ buffer: AVAudioBuffer) {
                guard let buffer = buffer as? AVAudioPCMBuffer, buffer.frameLength > 0 else {
                    done?()
                    done = nil
                    return
                }
                converter = converter ?? AVAudioConverter(from: buffer.format, to: format)
                if let converter, let ready = Microphone.convert(buffer, with: converter, to: format) { feed.yield(AnalyzerInput(buffer: ready)) }
            }
        }
    #endif
}
