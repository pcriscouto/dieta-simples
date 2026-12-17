import Foundation

/// A parte da conversa por voz que não depende do iPhone.
public enum VoicePrompt {
    /// Vai depois das instruções quando a pessoa falou em vez de escrever.
    public static let note = "\n\n" + Resource.text("pedido-voz")

    /// Na Conversa, a resposta também é lida em voz alta.
    public static let aloud = note + " A sua resposta vai ser lida em voz alta: use até duas frases curtas, sem abreviações. "
        + "Com \"ate\", diga só o que entendeu e termine com \"Confirmo?\", porque ela pode responder falando: \"Dois ovos e um café. Confirmo?\". "
        + "Se o nome de uma comida for um palpite seu, porque a transcrição não fez sentido, ponha \"unsure\": true no item de \"ate\" e termine com \"É isso?\"."

    /// A frase parou no meio: quem lista o que comeu para um pouco para lembrar.
    public static func isUnfinished(_ text: String) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.hasSuffix(",") else { return true }
        guard let last = text.slug.split(separator: "-").last.map(String.init) else { return false }
        return ["e", "com", "mais", "de", "do", "da", "um", "uma", "o", "a", "os", "as", "ou", "no", "na", "que", "tambem", "sem"].contains(last)
    }

    /// Tira do começo o que é a própria leitura voltando pelo microfone.
    public static func withoutEcho(_ heard: String, of spoken: String) -> String {
        let own = Set(spoken.slug.split(separator: "-"))
        let rest = heard.split(whereSeparator: \.isWhitespace).drop { word in
            word.description.slug.split(separator: "-").allSatisfy(own.contains)
        }
        return rest.joined(separator: " ")
    }

    /// A pessoa começou a falar por cima da leitura. Uma palavra só pode ser engano, a não ser que já seja uma resposta.
    public static func interrupts(_ heard: String, _ spoken: String) -> Bool {
        let rest = withoutEcho(heard, of: spoken)
        return rest.split(separator: " ").count >= 2 || VoiceReply(rest) != nil
    }

    /// O que já dá para falar de uma resposta que ainda está chegando: só frases inteiras.
    /// - Parameter spoken: quantos caracteres já foram falados.
    /// - Returns: a frase pronta para a voz e até onde ela vai.
    public static func next(in answer: String, after spoken: Int, isWhole: Bool) -> (text: String, end: Int)? {
        let rest = answer.dropFirst(spoken)
        guard !rest.isEmpty else { return nil }
        // O ponto de "1.810" e o de "Dr." no meio da frase não têm espaço ou maiúscula em seguida.
        let ends = rest.matches(of: /[.!?:]["”*]*\s+(?=[\p{Lu}\d*"“])|\n+/)
        guard let cut = isWhole ? rest.endIndex : ends.last?.range.upperBound else { return nil }
        let text = plain(String(rest[..<cut]))
        return (text, spoken + rest.distance(from: rest.startIndex, to: cut))
    }

    /// Sem os sinais de negrito e com as unidades por extenso.
    static func plain(_ text: String) -> String {
        text.replacing(/[*_#`]/, with: "")
            .replacing(/(\d)\s*kcal\b/) { "\($0.1) quilocalorias" }
            .replacing(/(\d)\s*g\b/) { "\($0.1) gramas" }
            .replacing(/(\d)\s*ml\b/) { "\($0.1) mililitros" }
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
