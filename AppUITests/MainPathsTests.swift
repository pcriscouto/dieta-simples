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

    /// O cabeçalho de Hoje é um botão só, com o dia, o cardápio e as calorias.
    @MainActor private func header(_ app: XCUIApplication, _ kcal: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", ", \(kcal) kcal")).firstMatch
    }

    /// Um botão do Cardápio, pelo começo do texto: o resto traz calorias e alimentos.
    @MainActor private func button(_ app: XCUIApplication, _ start: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    @MainActor func testMarkingAMealIsKeptAndCanBeUndone() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        expect(header(app, "0 de 1.810"))
        tap(app.buttons["Comi, 410 kcal"])
        // A primeira refeição oferece os lembretes, uma vez só.
        tap(app.buttons["Agora não"])
        expect(header(app, "410 de 1.810"))

        // Com o app fechado no meio do uso, a marca precisa estar gravada.
        app.terminate()
        app.launch()
        expect(header(app, "410 de 1.810"))

        tap(app.buttons["Café da manhã, 08:30, Ovos com pão"])
        tap(app.buttons["Desmarcar"])
        expect(header(app, "0 de 1.810"))

        tap(app.buttons["Comi, 410 kcal"])
        tap(app.buttons["Desfazer"])
        expect(header(app, "0 de 1.810"))
        expect(app.buttons["Comi, 410 kcal"])
    }

    @MainActor func testSwipingBetweenMeals() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        // Às 9h, a tela abre no café da manhã, e não na primeira refeição.
        expect(app.buttons["Comi, 410 kcal"])
        app.staticTexts["Ovos com pão"].swipeLeft()
        expect(app.staticTexts["Almoço, 12:30"])
        XCTAssertTrue(app.buttons["Almoço, 12:30, Frango com arroz"].isSelected)
        tap(app.buttons["Comi, 610 kcal"])
        tap(app.buttons["Agora não"])
        // Marcar passa sozinho para a próxima.
        expect(app.staticTexts["Lanche, 16:00"])
        app.staticTexts["Iogurte com aveia"].swipeRight()
        expect(app.buttons["Desmarcar"])
    }

    @MainActor func testChangingAMealAndDrinkingWater() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Trocar ou pular"])
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mingau de aveia'")).firstMatch)
        expect(app.buttons["Comi, 390 kcal"])

        tap(app.buttons["Trocar ou pular"])
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Comi outra coisa'")).firstMatch)
        expect(app.navigationBars["O que você comeu?"])
        tap(app.buttons["Fechar"])

        tap(app.buttons["Trocar ou pular"])
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pular café da manhã'")).firstMatch)
        expect(app.staticTexts["Frango com arroz"])

        tap(app.buttons["Somar 250 ml de água"])
        expect(app.buttons["Água, 0,25 L de 3,5 L"])
        tap(app.buttons["Desfazer 250 ml de água"])
        tap(app.buttons["Água, 0 L de 3,5 L"])
        tap(app.buttons["Somar 500 ml de água"])
        expect(app.buttons["Água, 0,5 L de 3,5 L"])
    }

    @MainActor func testEditingAMealChangesTheMenu() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Cardápio"])
        tap(button(app, "Pré-treino, 06:15"))
        tap(app.buttons["Editar refeição"])
        tap(app.buttons["15 minutos mais tarde"])
        tap(app.buttons["Salvar"])
        expect(button(app, "Pré-treino, 06:30"))
    }

    @MainActor func testChoosingTheDishAndThePlanOfADay() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Cardápio"])
        tap(button(app, "Café da manhã, 08:30, Ovos com pão"))
        tap(button(app, "Mingau de aveia"))
        // Um toque fora fecha a folha.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        expect(button(app, "Café da manhã, 08:30, Mingau de aveia"))

        tap(button(app, "Treino de manhã, "))
        tap(button(app, "Descanso"))
        expect(button(app, "Descanso, "))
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

    @MainActor func testChoosingReminders() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Comi, 410 kcal"])
        tap(app.buttons["Ao vivo: Fica até você marcar"])
        XCTAssertTrue(app.buttons["Ao vivo: Fica até você marcar"].isSelected)
        tap(app.buttons["Agora não"])

        let settings = {
            self.tap(app.buttons["Cardápio"])
            self.tap(app.buttons["Mais opções"])
            self.tap(app.buttons["Lembretes"])
        }
        settings()
        let all = app.switches["Lembretes"]
        expect(all)
        XCTAssertEqual(all.value as? String, "0")
        XCTAssertFalse(app.buttons["15 min antes"].exists)
    }
}
