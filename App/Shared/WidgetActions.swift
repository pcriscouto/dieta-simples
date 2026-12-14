import AppIntents

/// O que um botão de widget pede ao app.
nonisolated enum WidgetAction: Codable {
    case drink
    case eat(meal: String, day: String)
    /// Desfaz a marca recém-feita.
    case undo(meal: String, day: String)
    /// As vitaminas do mesmo horário.
    case take(doses: [String], group: Int, day: String)

    /// Um toque soma um copo.
    static let drinkMl = 250
    /// Quem responde; só o app preenche.
    @MainActor static var perform: ((WidgetAction) async -> Void)?

    /// Só o app grava o diário, então o botão roda no processo do app, sem abrir nenhuma tela.
    var intent: any AppIntent {
        #if compiler(>=6.4)
            if #available(iOS 27.0, *) { return WidgetTap(self) }
        #endif
        return SlowWidgetTap(self)
    }

    fileprivate var text: String { (try? String(decoding: JSONEncoder().encode(self), as: UTF8.self)) ?? "" }

    @MainActor fileprivate static func run(_ text: String) async {
        guard let action = try? JSONDecoder().decode(WidgetAction.self, from: Data(text.utf8)) else { return }
        await perform?(action)
    }
}

// O Xcode 26, que o GitHub usa nos testes, não conhece `allowedExecutionTargets`.
#if compiler(>=6.4)
struct WidgetTap: AppIntent {
    static let title: LocalizedStringResource = "Botão do widget"
    static let isDiscoverable = false
    @available(iOS 27.0, *) static var allowedExecutionTargets: IntentExecutionTargets { .main }

    @Parameter(title: "Ação") var action: String

    init() {}
    init(_ action: WidgetAction) { self.action = action.text }

    @MainActor func perform() async throws -> some IntentResult {
        await WidgetAction.run(action)
        return .result()
    }
}
#endif

/// `LiveActivityIntent` também roda no app, mas o iOS espera 3 segundos por uma Atividade ao Vivo antes de
/// redesenhar o widget tocado. Serve ao iOS 26 e à Central de Controle, que não aceita um tipo para cada versão.
struct SlowWidgetTap: LiveActivityIntent {
    static let title: LocalizedStringResource = "Botão do widget"
    static let isDiscoverable = false

    @Parameter(title: "Ação") var action: String

    init() {}
    init(_ action: WidgetAction) { self.action = action.text }

    @MainActor func perform() async throws -> some IntentResult {
        await WidgetAction.run(action)
        return .result()
    }
}
