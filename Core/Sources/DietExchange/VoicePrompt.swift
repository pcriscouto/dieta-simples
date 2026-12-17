import Foundation

/// A parte da conversa por voz que não depende do iPhone.
public enum VoicePrompt {
    /// Vai depois das instruções quando a pessoa falou em vez de escrever.
    public static let note = "\n\n" + Resource.text("pedido-voz")

    /// Na Conversa, a resposta fica só na tela: o cartão diz o que foi entendido, sem repetir em texto.
    public static let talk = note + " Responda em até duas frases curtas. Com \"ate\", mande só o bloco ```app, sem nenhum texto: "
        + "não repita o que ela disse nem peça para confirmar, porque o cartão já mostra tudo. "
        + "Se o nome de uma comida for um palpite seu, porque a transcrição não fez sentido, ponha \"unsure\": true no item de \"ate\"."

    /// A frase parou no meio: quem lista o que comeu para um pouco para lembrar.
    public static func isUnfinished(_ text: String) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.hasSuffix(",") else { return true }
        guard let last = text.slug.split(separator: "-").last.map(String.init) else { return false }
        return ["e", "com", "mais", "de", "do", "da", "um", "uma", "o", "a", "os", "as", "ou", "no", "na", "que", "tambem", "sem"].contains(last)
    }
}
