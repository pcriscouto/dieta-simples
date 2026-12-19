import DietDomain

/// O que vale destacar ao começar uma conversa, sem fazer um pedido à IA.
public struct ConversationStart {
    private let now: Int
    private let dayNumber: Int
    public let greeting: String
    public let meal: DayOverview.MealEntry?
    public let record: DayRecord?
    public let finished: Bool
    public let suggestion: String?
    /// O que o app notou do dia, para a Conversa abrir com uma opinião. `nil` sem acesso ao registro.
    public let reading: DayReading?

    /// - Parameter recent: os últimos dias, com hoje no fim, para ver o que se repete na semana.
    public init(_ diary: Diary, today: CalendarDay, minutes: Int, sharesLog: Bool, sharesDiet: Bool, recent: [CalendarDay] = []) {
        now = minutes
        dayNumber = today.number
        greeting = switch minutes {
        case 300..<720: "Bom dia"
        case 720..<1080: "Boa tarde"
        default: "Boa noite"
        }
        guard sharesLog, sharesDiet, let overview = diary.overview(of: today) else {
            (meal, record, finished, suggestion, reading) = (nil, nil, false, nil, nil)
            return
        }
        let reading = DayReading(diary, recent: recent.last == today ? recent : [today], minutes: minutes)
        self.reading = reading
        let next = overview.nextMeal(at: minutes)
        let current = diary.record(of: today)
        record = current
        meal = next
        finished = next == nil && !overview.meals.isEmpty
        if let note = reading.top {
            suggestion = note.question
        } else if finished {
            suggestion = DayBalance(current).insight
        } else if let next {
            let name = next.meal.name.lowercasedFirst
            if !current.entries.isEmpty, !current.isMinimum(.protein),
                let target = current.goal(.protein), current.value(.protein) < target {
                suggestion = "Qual opção de \(name) tem mais proteína?"
            } else {
                suggestion = "Que opções tenho para \(name)?"
            }
        } else {
            suggestion = nil
        }
    }
}

extension ConversationStart {
    public struct Opening: Equatable, Sendable {
        public let title: String
        public let invitation: String
    }

    /// A mesma conversa mantém a frase enquanto o contexto não mudar.
    public func opening(variation: Int) -> Opening {
        func pick(_ title: String, _ lines: [String]) -> Opening {
            Opening(title: title, invitation: lines[(dayNumber + abs(variation % lines.count)) % lines.count])
        }

        if finished {
            return pick("Dia registrado.", [
                "Como foi hoje?", "Vamos ver o saldo?", "O que deu certo?",
                "Como ficaram as metas?", "O que vale repetir?", "E amanhã, o que vai ter?",
            ])
        }
        guard let meal else {
            return pick(greeting + "!", [
                "O que você quer comer?", "Que tal algo novo?", "O que tem na cozinha?",
                "Doce ou salgado?", "O que vamos preparar?", "Qual é a boa de hoje?",
            ])
        }

        let distance = meal.meal.minutes - now
        if distance < -90 {
            return pick(greeting + "!", [
                "O que rolou no prato?", "Quer registrar algo?", "Como foi a refeição?",
                "O que você comeu?", "Vamos rever o dia?",
            ])
        }
        if distance > DayOverview.lead {
            switch meal.meal.type {
            case .lunch:
                return pick(greeting + "!", [
                    "Já pensou no almoço?", "O que vai ter no almoço?", "Almoço em casa ou fora?",
                    "Vamos montar o almoço?", "Que tal variar o almoço?",
                ])
            case .dinner:
                return pick(greeting + "!", [
                    "Já pensou no jantar?", "O que vai ter à noite?", "Vamos planejar o jantar?",
                    "Jantar em casa ou fora?", "Que tal um jantar novo?",
                ])
            default:
                return pick(greeting + "!", [
                    "O que vem a seguir?", "Quer adiantar o preparo?", "O que tem na geladeira?",
                    "Vamos pensar no menu?", "Algo rápido para depois?",
                ])
            }
        }

        switch meal.meal.type {
        case .breakfast:
            return pick(greeting + "!", [
                "Doce ou salgado?", "Que tal variar o café?", "Como vamos começar?",
                "Café sem pressa?", "O que vai bem agora?", "Fruta ou pão quentinho?",
            ])
        case .lunch:
            return pick("Hora do almoço.", [
                "O que te dá vontade?", "Que tal um prato novo?", "Algo rápido ou caprichado?",
                "O de sempre ou algo novo?", "O que vai no prato?", "Vamos combinar sabores?",
            ])
        case .dinner:
            return pick("Hora do jantar.", [
                "O que sai da cozinha?", "Que tal algo quentinho?", "Vamos inventar um prato?",
                "O que temos em casa?", "Repetir ou experimentar?", "Qual é a pedida?",
            ])
        case .morningSnack, .afternoonSnack, .eveningSnack:
            return pick(meal.meal.type == .eveningSnack ? "Hora da ceia." : "Hora do lanche.", [
                "Doce ou salgado?", "Que tal algo crocante?", "Tem fruta por aí?",
                "Algo para levar?", "Que tal uma pausa?", "Vamos variar o lanche?",
            ])
        case .custom:
            return pick(greeting + "!", [
                "O que vai bem agora?", "Vamos explorar sabores?", "Quer uma ideia rápida?",
                "Que tal sair da rotina?", "O que temos à mão?",
            ])
        }
    }
}
