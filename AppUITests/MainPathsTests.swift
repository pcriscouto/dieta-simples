import XCTest

/// Os caminhos que não podem quebrar: marcar, editar e importar. As regras têm testes próprios no `Core`.
final class MainPathsTests: XCTestCase {
    /// Cada teste começa com o app vazio, às 9h de uma quarta-feira.
    @MainActor private func open(_ settings: [String: String] = [:]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(pt-BR)", "-AppleLocale", "pt_BR"]
        app.launchEnvironment = ["DIETA_PASTA": "teste-\(UUID().uuidString)", "DIETA_HORA": "9"].merging(settings) { $1 }
        app.launch()
        return app
    }

    @MainActor private func tap(_ button: XCUIElement, line: UInt = #line) {
        XCTAssertTrue(button.waitForExistence(timeout: 10), "Não achei \(button)", line: line)
        button.tap()
    }

    @MainActor private func expect(_ element: XCUIElement, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "Não achei \(element)", line: line)
    }

    @MainActor func testMarkingAMealIsKeptAndCanBeUndone() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        expect(app.staticTexts["0 de 1.810 kcal"])
        tap(app.buttons["Comi, 410 kcal"])
        expect(app.staticTexts["410 de 1.810 kcal"])

        // Com o app fechado no meio do uso, a marca precisa estar gravada.
        app.terminate()
        app.launch()
        expect(app.staticTexts["410 de 1.810 kcal"])

        tap(app.buttons["Desmarcar Café da manhã"])
        tap(app.alerts.buttons["Desmarcar"])
        expect(app.staticTexts["0 de 1.810 kcal"])
    }

    @MainActor func testEditingAMealChangesTheMenu() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Cardápio"])
        tap(app.buttons["Editar Pré-treino, 06:15"])
        tap(app.buttons["15 minutos mais tarde"])
        tap(app.buttons["Salvar"])
        expect(app.buttons["Editar Pré-treino, 06:30"])
    }

    @MainActor func testImportingTheAnswerOfTheAI() {
        let diet = """
            {"format":"liferoutine.diet","version":4,
             "foods":[{"key":"ovo","name":"Ovo","basis":"per100g","kcal":143,"proteinG":13}],
             "plans":[{"plan":{"name":"Todo dia"},"meals":[
               {"key":"cafe","type":"breakfast","name":"Café da manhã","time":"08:30","days":"daily",
                "options":[{"name":"Ovos mexidos","items":[{"food":"ovo","quantity":100,"unit":"grams"}]}]}]}]}
            """
        let app = open(["DIETA_COPIADO": "Aqui está:\n```json\n\(diet)\n```"])
        tap(app.buttons["Importar minha dieta"])
        tap(app.buttons["Colar resposta"])
        tap(app.buttons["Usar esta dieta"])
        expect(app.staticTexts["Ovos mexidos"])
        expect(app.buttons["Comi, 140 kcal"])
    }
}
