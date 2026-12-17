import AVFoundation
import ChatGPT
import DietApplication
import DietExchange
import SwiftUI

/// A Conversa falada, no lugar do campo de escrever. Só a pessoa fala: a resposta vem na tela, sem som. Cada comida vira um
/// prato ao ser dita, o anel mostra quando a fala vai, e uma resposta curta resolve o cartão sem tocar nele.
struct VoiceTalk: View {
    @Environment(AppModel.self) private var model
    @Environment(ChatGPTSession.self) private var chatGPT
    @Environment(\.scenePhase) private var scenePhase
    @State private var listener = Listener()
    @State private var problem: Listener.Failure?
    /// Ninguém falou: o microfone desliga, e um toque liga de novo.
    @State private var isResting = false
    @State private var confirmations = 0
    let conversation: Conversation
    let onEnd: () -> Void

    private enum Moment { case preparing, resting, listening, thinking }

    private var moment: Moment {
        if conversation.isAnswering { return .thinking }
        if isResting { return .resting }
        return listener.state == .listening ? .listening : .preparing
    }

    /// O que a pessoa está dizendo.
    private var heard: String { listener.text }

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
            orb
                .frame(maxWidth: .infinity)
                .overlay(alignment: .trailing) { close }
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
        .onChange(of: conversation.messages.count) {
            // Também a que veio de um toque.
            if conversation.messages.last?.role == .user { isResting = false }
        }
        // A tela já explica o que deu errado.
        .onChange(of: conversation.problem != nil) { _, hasProblem in if hasProblem { rest() } }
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
                VoiceOrb(size: 84, level: listener.level, isPulsing: moment == .thinking || moment == .preparing)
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

    private var close: some View {
        Button("Encerrar a conversa por voz", systemImage: "xmark", action: onEnd)
            .labelStyle(.iconOnly)
            .font(.headline)
            .foregroundStyle(.ink)
            .frame(width: 48, height: 48)
            .background(.soft, in: .circle)
            .contentShape(.circle)
            .buttonStyle(.plain)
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
        case .preparing: "Preparando"
        case .thinking: "Pensando"
        }
    }

    // MARK: Conversa

    private func tapOrb() {
        switch moment {
        case .resting: isResting = false
        case .listening: listener.text.isEmpty ? rest() : listener.finish()
        case .preparing, .thinking: break
        }
    }

    private func rest() {
        isResting = true
        listener.finish()
    }

    private func say(_ text: String) {
        switch conversation.understand(text, model) {
        case .done:
            confirmations += 1
            onEnd()
        case .changed: break
        case nil:
            withAnimation { conversation.send(text, isSpoken: true, chatGPT, model) }
        }
    }

    private func talk() async {
        defer { VoiceAudio.stop() }
        do {
            while !Task.isCancelled && conversation.isTalking {
                guard !isResting else {
                    VoiceAudio.stop()
                    while isResting { try await Task.sleep(for: .milliseconds(80)) }
                    continue
                }
                let heard = try await listener.listen { conversation.isAnswering }
                guard !heard.isEmpty else {
                    isResting = true
                    continue
                }
                // Falou antes de o cartão terminar de chegar.
                while conversation.isAnswering { try await Task.sleep(for: .milliseconds(80)) }
                guard conversation.isTalking, !Task.isCancelled, !isResting else { continue }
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
