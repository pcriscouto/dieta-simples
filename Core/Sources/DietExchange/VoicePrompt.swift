import Foundation

/// A parte da conversa por voz que não depende do iPhone.
public enum VoicePrompt {
    /// Vai depois das instruções quando a pessoa falou em vez de escrever.
    public static let note = "\n\n" + Resource.text("pedido-voz")

    /// A frase parou no meio: quem lista o que comeu para um pouco para lembrar.
    public static func isUnfinished(_ text: String) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.hasSuffix(",") else { return true }
        guard let last = text.slug.split(separator: "-").last.map(String.init) else { return false }
        return ["e", "com", "mais", "de", "do", "da", "um", "uma", "o", "a", "os", "as", "ou", "no", "na", "que", "tambem", "sem"].contains(last)
    }
}
