import ActivityKit
import AppIntents
import Foundation

/// Um lembrete na tela bloqueada e na Dynamic Island. Compilado no app, que agenda, e na extensão, que desenha.
///
/// Só leva textos prontos: a extensão não conhece a dieta.
nonisolated struct ReminderActivity: ActivityAttributes, Hashable {
    struct ContentState: Codable, Hashable {
        /// "Almoço"
        var name: String
        /// "12:30"
        var time: String
        /// O prato ou, só de vitaminas, o nome delas.
        var title: String
        /// "610 kcal" ou, quando há, as vitaminas para tomar junto.
        var detail: String
        var symbol: String
        /// Nome do arquivo em `SharedPhotos`.
        var photo: String?
        var hasVitamins: Bool
        /// A resposta, por alguns segundos antes de sair da tela: "Marcado".
        var answer: String?
    }

    /// `Reminder.ID`
    var id: String
    var start: Date
    var day: String
    /// Vazio quando é só de vitaminas.
    var meal: String
    var vitamins: [String]
}

nonisolated enum ReminderAnswer: String {
    case everything, mealOnly, skip
}

/// Um botão da Atividade ao Vivo. O iOS executa isto no processo do app, sem abrir nenhuma tela.
struct AnswerReminder: LiveActivityIntent {
    static let title: LocalizedStringResource = "Responder ao lembrete"
    static let isDiscoverable = false
    /// Quem responde; só o app preenche.
    @MainActor static var respond: ((_ id: String, _ answer: ReminderAnswer) async -> Void)?

    @Parameter(title: "Lembrete") var id: String
    @Parameter(title: "Resposta") var answer: String

    init() {}

    init(_ answer: ReminderAnswer, to id: String) {
        self.id = id
        self.answer = answer.rawValue
    }

    @MainActor func perform() async throws -> some IntentResult {
        if let answer = ReminderAnswer(rawValue: answer) { await Self.respond?(id, answer) }
        return .result()
    }
}

/// As fotos pequenas que a extensão mostra: ela não enxerga a pasta de fotos do app.
nonisolated enum SharedPhotos {
    static var folder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.com.liferoutine.dietasimples")?
            .appending(path: "lembretes", directoryHint: .isDirectory)
    }
}
