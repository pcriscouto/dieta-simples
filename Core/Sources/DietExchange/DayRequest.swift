import DietDomain
import Foundation

extension ChatAnswer {
    /// Consultas diretas ao diário. Pedidos de orientação ou mudança continuam com o ChatGPT.
    public static func localDay(
        _ question: String, days: [CalendarDay], previous: DayView?, sharing: ChatSharing
    ) -> ChatAnswer? {
        guard sharing.log, days.count >= 2 else { return nil }
        let words = question.slug
            .replacing(/^(?:por-favor-)?(?:poderia-|pode-)?(?:me-)?(?:mostre-|mostrar-|ver-|quero-ver-|quero-)?/, with: "")
            .replacing(/-por-favor$/, with: "")
        let date: CalendarDay?
        if words.hasSuffix("-ontem") || words == "ontem" {
            date = days[days.count - 2]
        } else if words.hasSuffix("-hoje") || words == "hoje" {
            date = days.last
        } else {
            date = previous?.day
        }
        guard let date else { return nil }
        let subject = words.replacing(/(?:-de)?-(?:hoje|ontem)$/, with: "")
        let measure: DietDomain.Measure?
        switch subject {
        case "como-foi", "como-foi-meu-dia", "como-foi-o-dia", "meu-dia", "dia", "resumo", "resumo-do-dia",
             "resumo-do-meu-dia", "comparar-com-minhas-metas", "minhas-metas":
            measure = nil
        case "algo-mais-visual", "mais-visual", "um-grafico", "em-grafico", "em-barras", "uma-visao-geral":
            // Alterne entre o retrato do dia e as barras por refeição.
            measure = previous?.measure == nil ? .calories : nil
        case "o-que-comi", "o-que-eu-comi", "detalhar-refeicoes", "refeicoes", "calorias-por-refeicao":
            measure = .calories
        case "proteina-por-refeicao", "proteinas-por-refeicao": measure = .protein
        case "carboidrato-por-refeicao", "carboidratos-por-refeicao": measure = .carbs
        case "gordura-por-refeicao", "gorduras-por-refeicao": measure = .fat
        default:
            if subject.wholeMatch(of: /detalhar(?:-um-pouco)?(?:-mais)?(?:-o-que-(?:eu-)?comi(?:-e-essas-coisas)?)?/) != nil {
                measure = .calories
            } else if previous != nil, subject.split(separator: "-").count <= 12,
                !Set(subject.split(separator: "-")).isDisjoint(with: ["representacao", "visualizacao", "apresentacao"]),
                subject.contains("-nao-") || subject.hasPrefix("nao-gostei-")
            {
                measure = nil
            } else {
                return nil
            }
        }
        var answer = ChatAnswer("", diet: nil, own: [])
        answer.day = DayView(day: date, measure: measure)
        return answer
    }
}
