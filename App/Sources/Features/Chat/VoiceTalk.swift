import AVFoundation
import ChatGPT
import DietApplication
import DietExchange
import SwiftUI

/// A Conversa falada, no lugar do campo de escrever. Ouve o tempo todo, até por cima da própria voz: cada comida vira um prato
/// ao ser dita, o anel mostra quando a fala vai, e uma resposta curta resolve o cartão sem tocar nele.
struct VoiceTalk: View {
    @Environment(AppModel.self) private var model
    @Environment(ChatGPTSession.self) private var chatGPT
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("conversa.voz.leitura") private var readsAloud = true
    @State private var listener = Listener()
    @State private var speaker = Speaker()
    @State private var problem: Listener.Failure?
    /// Ninguém falou: o microfone desliga, e um toque liga de novo.
    @State private var isResting = false
    @State private var confirmations = 0
    /// A voz está na resposta do ChatGPT, e não numa frase do app: é ela que escurece na tela.
    @State private var isReadingAnswer = false
    let conversation: Conversation
    let onEnd: () -> Void

    private enum Moment { case preparing, resting, listening, thinking, speaking }

    private var moment: Moment {
        if speaker.isSpeaking { return .speaking }
        if conversation.isAnswering { return .thinking }
        if isResting { return .resting }
        return listener.state == .listening ? .listening : .preparing
    }

    /// O que a pessoa está dizendo. Por cima da leitura, só quando já a interrompeu.
    private var heard: String { speaker.isSpeaking ? "" : listener.text }

    var body: some View {
        let foods = SpokenFood.all(in: heard)
        VStack(spacing: 12) {
            if !heard.isEmpty {
                Text(sentence(foods))
                    .font(.title3.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .truncationMode(.head)
                    .frame(maxWidth: .infinity)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.updatesFrequently)
                if !foods.isEmpty {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(foods.suffix(4), id: \.emojiAndLabel) { food in
                            FoodPlate(emoji: food.emoji, label: food.label, size: 56)
                                .frame(width: 76)
                                .transition(.scale(scale: 0.4).combined(with: .opacity))
                        }
                    }
                }
            } else if !replies.isEmpty {
                FlowLayout(alignment: .center, spacing: 6) {
                    ForEach(replies, id: \.self) { reply in
                        Button("“\(reply)”") { say(reply) }
                            .font(.subheadline.weight(.semibold))
                            .buttonStyle(.pill(.soft, height: 44, fullWidth: false, inset: 12))
                            .accessibilityLabel(reply)
                    }
                }
                .transition(.opacity)
            }
            HStack {
                round(readsAloud ? "speaker.wave.2" : "speaker.slash", "Ler a resposta em voz alta") {
                    readsAloud.toggle()
                    if !readsAloud { speaker.silence() }
                }
                .accessibilityValue(readsAloud ? "Ligado" : "Desligado")
                Spacer()
                orb
                Spacer()
                round("xmark", "Encerrar a conversa por voz", action: onEnd)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 6)
        .background(.white, in: .rect(cornerRadius: 32))
        .animation(.spring(duration: 0.4, bounce: 0.25), value: foods)
        .animation(.snappy, value: moment)
        .animation(.snappy, value: replies)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: foods.count) { $1 > $0 }
        .sensoryFeedback(.success, trigger: confirmations)
        .task { await LongWork.run(keepsScreenOn: true, talk) }
        .onChange(of: listener.text) {
            // O eco já ficou de fora: o que sobra é a pessoa falando por cima.
            if speaker.isSpeaking, VoicePrompt.interrupts(listener.text, "") { speaker.silence() }
        }
        .onChange(of: conversation.arriving) { if let text = conversation.arriving { read(text) } }
        .onChange(of: conversation.messages.count) {
            guard let last = conversation.messages.last else { return }
            if last.role == .user {
                // Também a que veio de um toque.
                isResting = false
                speaker.begin()
                isReadingAnswer = true
                conversation.wordsRead = readsAloud ? 0 : nil
            } else if let answer = last.answer {
                read(answer.text, isWhole: true)
            }
        }
        .onChange(of: speaker.isSpeaking ? speaker.wordsRead : nil) { _, read in conversation.wordsRead = isReadingAnswer ? read : nil }
        // A tela já explica o que deu errado.
        .onChange(of: conversation.problem != nil) { _, hasProblem in if hasProblem { rest() } }
        .onDisappear { conversation.wordsRead = nil }
        // Fora do app ou numa ligação, o microfone não é nosso.
        .onChange(of: scenePhase) { if scenePhase == .background { onEnd() } }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification).receive(on: RunLoop.main)) { note in
            if note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue { onEnd() }
        }
        .voiceProblem(Binding { problem } set: { problem = $0; if $0 == nil { onEnd() } })
    }

    // MARK: Partes

    private var orb: some View {
        Button(action: tapOrb) {
            ZStack {
                VoiceOrb(size: 84, level: listener.level, isPulsing: moment == .thinking || moment == .speaking || moment == .preparing)
                    .scaleEffect(moment == .thinking ? 0.85 : 1)
                    .grayscale(isOff ? 1 : 0)
                    .opacity(isOff ? 0.4 : 1)
                SilenceRing(remaining: heard.isEmpty ? nil : listener.remaining).frame(width: 106, height: 106)
                if isOff { Image(systemName: "mic.fill").font(.title).foregroundStyle(.ink) }
            }
            .frame(height: 118)
        }
        .buttonStyle(.plain)
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(orbLabel)
    }

    private var isOff: Bool { moment == .resting }

    private func round(_ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(label, systemImage: symbol, action: action)
            .labelStyle(.iconOnly)
            .font(.headline)
            .foregroundStyle(.ink)
            .frame(width: 48, height: 48)
            .background(.soft, in: .circle)
            .contentShape(.circle)
            .buttonStyle(.plain)
            .contentTransition(.symbolEffect(.replace))
    }

    /// As comidas reconhecidas ficam em verde.
    private func sentence(_ foods: [SpokenFood]) -> AttributedString {
        var sentence = AttributedString()
        for (index, word) in SpokenFood.words(of: heard).enumerated() {
            var part = AttributedString(index == 0 ? word : " " + word)
            if foods.contains(where: { $0.words.contains(index) }) { part.foregroundColor = .leaf }
            sentence += part
        }
        return sentence
    }

    /// O que dá para responder agora, falando ou tocando.
    private var replies: [String] {
        guard !conversation.isAnswering, let last = conversation.messages.last, let answer = last.answer else { return [] }
        var replies = conversation.openIdeas(model).first?.replies(now: model.currentMinutes) ?? []
        if replies.isEmpty, last.accepted == nil, !answer.changes.isEmpty, model.diary.canApply(answer.changes) { replies = ["Pode"] }
        return Array((replies + answer.replies.filter { !replies.contains($0) }).prefix(3))
    }

    private var orbLabel: String {
        switch moment {
        case .resting: "Falar"
        case .listening: listener.text.isEmpty ? "Ouvindo" : "Terminei de falar"
        case .speaking: "Interromper"
        case .preparing: "Preparando"
        case .thinking: "Pensando"
        }
    }

    // MARK: Conversa

    private func tapOrb() {
        switch moment {
        case .resting: isResting = false
        case .listening: listener.text.isEmpty ? rest() : listener.finish()
        case .speaking: speaker.silence()
        case .preparing, .thinking: break
        }
    }

    private func rest() {
        isResting = true
        speaker.silence()
        listener.finish()
    }

    private func read(_ text: String, isWhole: Bool = false) {
        if readsAloud { speaker.feed(text, isWhole: isWhole) }
    }

    private func say(_ text: String) {
        switch conversation.understand(text, model) {
        case .done:
            confirmations += 1
            onEnd()
        case .changed(let phrase):
            speaker.begin()
            isReadingAnswer = false
            read(phrase, isWhole: true)
        case nil:
            withAnimation { conversation.send(text, isSpoken: true, chatGPT, model) }
        }
    }

    private func talk() async {
        defer {
            speaker.silence()
            VoiceAudio.stop()
        }
        // Continua ouvindo enquanto pensa e fala, para a pessoa poder interromper.
        let surroundings = Listener.Surroundings {
            conversation.isAnswering || speaker.isSpeaking
        } speech: {
            speaker.echo
        }
        do {
            while !Task.isCancelled {
                guard !isResting else {
                    try await Task.sleep(for: .milliseconds(80))
                    continue
                }
                let heard = try await listener.listen(surroundings)
                guard !heard.isEmpty else {
                    isResting = true
                    continue
                }
                // Falou antes de o cartão terminar de chegar.
                while conversation.isAnswering { try await Task.sleep(for: .milliseconds(80)) }
                speaker.silence()
                withAnimation(.snappy) { say(heard) }
            }
        } catch let failure as Listener.Failure {
            problem = failure
        } catch {}
    }
}

extension SpokenFood {
    /// Outra quantidade é outro prato pousando.
    fileprivate var emojiAndLabel: String { emoji + label }
}
