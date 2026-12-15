import AVFoundation
import ChatGPT
import DietApplication
import SwiftUI

/// A Conversa falada, no lugar do campo de escrever: ouve, manda, lê a resposta em voz alta e volta a ouvir. As falas e os
/// cartões continuam aparecendo em cima, e dá para tocar neles.
struct VoiceTalk: View {
    @Environment(AppModel.self) private var model
    @Environment(ChatGPTSession.self) private var chatGPT
    @Environment(\.scenePhase) private var scenePhase
    @State private var listener = Listener()
    @State private var speaker = Speaker()
    @State private var problem: Listener.Failure?
    let conversation: Conversation
    let onEnd: () -> Void

    private enum Moment { case preparing, listening, thinking, speaking }

    private var moment: Moment {
        if speaker.isSpeaking { return .speaking }
        return switch listener.state {
        case .listening: .listening
        case .preparing: .preparing
        case .idle: conversation.isAnswering ? .thinking : .preparing
        }
    }

    var body: some View {
        VStack(spacing: 2) {
            Button(action: tapOrb) { VoiceOrb(size: 96, level: listener.level, isPulsing: moment != .listening) }
                .buttonStyle(.plain)
                .accessibilityElement()
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(orbLabel)
            Text(caption)
                .font(isHearing ? .body.weight(.semibold) : .subheadline)
                .foregroundStyle(isHearing ? Color.ink : .muted)
                .contentTransition(.opacity)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .truncationMode(.head)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .overlay(alignment: .topTrailing) {
            Button("Encerrar a conversa por voz", systemImage: "xmark", action: onEnd)
                .labelStyle(.iconOnly)
                .font(.headline)
                .foregroundStyle(.ink)
                .frame(width: 44, height: 44)
                .background(.soft, in: .circle)
                .buttonStyle(.plain)
                .padding(12)
        }
        .background(.white, in: .rect(cornerRadius: 32))
        .animation(.snappy, value: moment)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: moment == .listening)
        .task { await LongWork.run(keepsScreenOn: true, talk) }
        // Um toque numa resposta pronta vale como fala: para de ouvir ou de ler e segue com ela.
        .onChange(of: conversation.isAnswering && listener.state == .listening) { _, isInterrupted in
            if isInterrupted { listener.finish() }
        }
        .onChange(of: conversation.messages.count) {
            if conversation.messages.last?.role == .user, speaker.isSpeaking { speaker.silence() }
        }
        // Fora do app ou numa ligação, o microfone não é nosso.
        .onChange(of: scenePhase) { if scenePhase == .background { onEnd() } }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification).receive(on: RunLoop.main)) { note in
            if note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue { onEnd() }
        }
        .voiceProblem(Binding { problem } set: { problem = $0; if $0 == nil { onEnd() } })
    }

    private var isHearing: Bool { moment == .listening && !listener.text.isEmpty }

    private var caption: String {
        switch moment {
        case .preparing: "Preparando"
        case .listening: listener.text.isEmpty ? "Pode falar" : listener.text
        case .thinking: "Pensando"
        case .speaking: "Toque para interromper"
        }
    }

    private var orbLabel: String {
        switch moment {
        case .listening: "Terminei de falar"
        case .speaking: "Interromper"
        case .preparing, .thinking: caption
        }
    }

    private func tapOrb() {
        switch moment {
        case .listening: listener.finish()
        case .speaking: speaker.silence()
        case .preparing, .thinking: break
        }
    }

    private func talk() async {
        defer {
            speaker.silence()
            VoiceAudio.stop()
        }
        do {
            while !Task.isCancelled {
                if !conversation.isAnswering {
                    let heard = try await listener.listen()
                    if !conversation.isAnswering {
                        // O silêncio encerra a conversa.
                        guard !heard.isEmpty else { return onEnd() }
                        withAnimation { conversation.send(heard, isSpoken: true, chatGPT, model) }
                    }
                }
                speaker.begin()
                while let arriving = conversation.arriving {
                    speaker.feed(arriving)
                    try await Task.sleep(for: .milliseconds(120))
                }
                // Parou ou deu errado: a tela já explica.
                guard conversation.problem == nil, let answer = conversation.messages.last?.answer else { return onEnd() }
                speaker.feed(answer.text, isWhole: true)
                await speaker.finish()
            }
        } catch let failure as Listener.Failure {
            problem = failure
        } catch {}
    }
}
