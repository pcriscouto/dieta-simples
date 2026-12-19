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
        // As abas ficam embaixo da folha da Conversa: primeiro ela desce.
        let close = XCUIApplication().buttons["Fechar a Conversa"]
        if ["Hoje", "Plano"].contains(button.label), close.exists {
            close.tap()
            XCTAssertTrue(close.waitForNonExistence(timeout: 10), line: line)
        }
        reveal(button)
        button.tap()
    }

    /// O dock e o campo da Conversa flutuam sobre o pé da tela, e o XCUITest não sabe disso: o que está atrás deles
    /// sobe antes do toque.
    @MainActor private func reveal(_ element: XCUIElement) {
        let app = XCUIApplication()
        let screen = app.windows.firstMatch.frame
        // O dock e o campo, com os botões deles, já estão à vista.
        let fixed: Set<String> = [
            "Hoje", "Plano", "Peça ou conte", "Fechar a Conversa", "Falar com o ChatGPT", "Ditar", "Ditar mais", "Enviar", "Parar e revisar",
            "Cancelar ditado", "Parar", "Anexar foto ou PDF", "Tirar o anexo", "Mensagem", "Gerenciar",
        ]
        guard !fixed.contains(element.label), element.elementType != .textView, element.elementType != .textField else { return }
        func top() -> CGFloat? {
            var tops: [CGFloat] = []
            let tab = app.buttons["Hoje"]
            if tab.exists, !tab.frame.isEmpty { tops.append(tab.frame.minY - 10) }
            for field in [app.textViews.firstMatch, app.textFields.firstMatch] where field.exists && !field.frame.isEmpty {
                tops.append(field.frame.minY - 12)
            }
            return tops.min()
        }
        for _ in 0..<4 {
            let frame = element.frame
            guard !frame.isEmpty, frame.height < screen.height / 2, let limit = top(), frame.maxY > limit, frame.midY < screen.maxY + 400 else { return }
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -200)))
        }
    }

    /// O dia grande no alto de Hoje: a barra de desfazer o cobre por alguns segundos, e mesmo depois o XCUITest às vezes
    /// não o dá como "hittable". O toque vai no centro dele.
    @MainActor private func tapTitle(_ button: XCUIElement, line: UInt = #line) {
        XCTAssertTrue(button.waitForExistence(timeout: 10), "Não achei \(button)", line: line)
        let start = Date()
        while !button.isHittable, Date().timeIntervalSince(start) < 10 { RunLoop.current.run(until: .now + 0.25) }
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

    @MainActor private func expect(_ element: XCUIElement, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "Não achei \(element)", line: line)
    }

    /// As calorias, no cabeçalho de Hoje.
    @MainActor private func header(_ app: XCUIApplication, _ kcal: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", ", \(kcal) kcal")).firstMatch
    }

    /// Um botão do Plano, pelo começo do texto: o resto traz calorias e alimentos.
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

        // Comida às 9h, é às 9h que ela aparece.
        tap(app.buttons["Café da manhã, 9h, Ovos com pão"])
        tap(app.buttons["Desmarcar"])
        expect(header(app, "0 de 1.810"))

        tap(app.buttons["Comi, 410 kcal"])
        tap(app.buttons["Desfazer"])
        expect(header(app, "0 de 1.810"))
        expect(app.buttons["Comi, 410 kcal"])
    }

    @MainActor func testTheDateOpensTheHistoryAndFixesADay() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Quarta, 16"])
        expect(app.staticTexts["Dezembro"])
        // Hoje já está na tela de trás.
        XCTAssertFalse(app.buttons["Marcar"].exists)

        tap(app.buttons["Terça, dia 15"])
        tap(app.buttons["Marcar"])
        expect(app.buttons["Voltar para hoje"])
        tap(button(app, "Comi, "))
        tap(app.buttons["Agora não"])

        // A data abre o histórico no dia que está na tela.
        tapTitle(app.buttons["Terça, 15"])
        expect(app.buttons["Corrigir"])
        expect(app.staticTexts["Calorias, média de 390 kcal"])
        tap(app.buttons["Ver resumo do dia"])
        expect(app.staticTexts["3 refeições ficaram sem marca. O total é parcial."])
        tap(app.buttons["Fechar"].firstMatch)
        tap(app.buttons["Água"])
        expect(app.staticTexts["meta 3,5 L"])
        tap(app.buttons["Mês anterior"])
        expect(app.staticTexts["Novembro"])
        XCTAssertFalse(app.buttons["Mês anterior"].isEnabled)
        tap(app.buttons["Fechar"])
        tap(app.buttons["Voltar para hoje"])
        expect(app.buttons["Quarta, 16"])

        // A aba já aberta também volta para hoje.
        tap(app.buttons["Quarta, 16"])
        tap(app.buttons["Terça, dia 15"])
        tap(app.buttons["Corrigir"])
        expect(app.buttons["Terça, 15"])
        tap(app.buttons["Hoje"])
        expect(app.buttons["Quarta, 16"])
    }

    /// Um dia que passou sem marca se resolve num toque, e volta atrás também.
    @MainActor func testFollowingThePlanOnABlankDay() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Quarta, 16"])
        tap(app.buttons["Terça, dia 15"])
        tap(app.buttons["Marcar"])
        tap(app.buttons["Segui o plano"])
        expect(app.staticTexts["Dia marcado como o plano"])
        XCTAssertFalse(app.buttons["Segui o plano"].exists)
        tap(app.buttons["Desfazer"])
        expect(app.buttons["Segui o plano"])
    }

    @MainActor func testChangingThePlanOfToday() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Treino de manhã"])
        expect(app.staticTexts["Como é seu dia hoje?"])
        tap(button(app, "Descanso, "))
        expect(app.buttons["Descanso"])
        expect(header(app, "0 de 1.610"))
    }

    @MainActor func testSwipingBetweenMeals() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        // Às 9h, a tela abre no café da manhã, e não na primeira refeição.
        expect(app.buttons["Comi, 410 kcal"])
        // Às 9h, entre o café e o almoço, fica o "+".
        app.staticTexts["Ovos com pão"].swipeLeft()
        expect(app.staticTexts["O que você comeu?"])
        XCTAssertTrue(app.buttons["Comi algo a mais, 9h"].isSelected)
        app.staticTexts["O que você comeu?"].swipeLeft()
        expect(app.staticTexts["Almoço, 12h30"])
        XCTAssertTrue(app.buttons["Almoço, 12h30, Frango com arroz"].isSelected)
        tap(app.buttons["Comi, 610 kcal"])
        tap(app.buttons["Agora não"])
        // Marcar passa sozinho para a próxima.
        expect(app.staticTexts["Lanche, 16h"])
        app.staticTexts["Iogurte com aveia"].swipeRight()
        expect(app.buttons["Desmarcar"])
    }

    @MainActor func testChangingAMealAndDrinkingWater() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Outra coisa"])
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Mingau de aveia'")).firstMatch)
        expect(app.buttons["Comi, 390 kcal"])

        tap(app.buttons["Outra coisa"])
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Comi outra coisa'")).firstMatch)
        expect(app.navigationBars["O que você comeu?"])
        tap(app.buttons["Fechar"])

        tap(app.buttons["Outra coisa"])
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pular café da manhã'")).firstMatch)
        expect(app.staticTexts["Frango com arroz"])

        tap(app.buttons["Somar 250 ml de água"])
        expect(app.buttons["Água, 0,25 L de 3,5 L"])
        tap(app.buttons["Desfazer 250 ml de água"])
        tap(app.buttons["Água, 0 L de 3,5 L"])
        tap(app.buttons["Somar 500 ml de água"])
        expect(app.buttons["Água, 0,5 L de 3,5 L"])
    }

    /// À tarde, o café da manhã ficou para trás: pular está à vista, e o toque longo num prato da fila marca sem abrir o cartão.
    @MainActor func testSkippingAForgottenMealAndMarkingFromTheStrip() {
        let app = open(["DIETA_HORA": "14"])
        tap(app.buttons["Experimentar com um exemplo"])
        tap(button(app, "Café da manhã, "))
        tap(app.buttons["Pulei café da manhã"])
        XCTAssertTrue((button(app, "Café da manhã, ").value as? String)?.hasPrefix("Pulada") == true)
        // Um toque fora do "Desfazer" fecha o aviso e mantém a marca.
        tap(app.staticTexts["Café da manhã: pulou"])
        expect(header(app, "0 de 1.810"))
        XCTAssertTrue((button(app, "Café da manhã, ").value as? String)?.hasPrefix("Pulada") == true)

        button(app, "Almoço, ").press(forDuration: 1)
        tap(app.buttons["Comi"])
        tap(app.buttons["Agora não"])
        XCTAssertTrue((button(app, "Almoço, ").value as? String)?.hasPrefix("Comida") == true)
    }

    @MainActor func testTakingTheVitaminsOfAMarkedMeal() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Comi, 410 kcal"])
        tap(app.buttons["Agora não"])
        // A tela já está no almoço, mas as do café ainda estão à mão.
        let bar = app.buttons["Tomei Creatina e Multivitamínico"]
        tap(bar)
        XCTAssertEqual(bar.value as? String, "Tomada")
        tap(app.buttons["Desfazer"])
        expect(header(app, "0 de 1.810"))
        expect(app.buttons["Comi, 410 kcal"])
        XCTAssertEqual(app.buttons["Creatina e Multivitamínico"].value as? String, "Não tomada")
    }

    @MainActor func testUndoingWaterFromTheOtherSizes() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Água, 0 L de 3,5 L"])
        tap(app.buttons["Somar 750 ml de água"])
        tap(app.buttons["Somar 250 ml de água"])
        tap(app.buttons["Desfazer 1.000 ml de água"])
        expect(app.buttons["Água, 0 L de 3,5 L"])
    }

    @MainActor func testChangingTheWaterGoal() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Água, 0 L de 3,5 L"])
        tap(app.buttons["Diminuir a meta"])
        tap(app.buttons["Diminuir a meta"])
        expect(app.staticTexts["Meta de água, 3 L"])
        tap(app.buttons["Somar 500 ml de água"])
        expect(app.buttons["Água, 0,5 L de 3 L"])
    }

    @MainActor func testClosingTheDay() {
        let app = open(["DIETA_HORA": "21"])
        tap(app.buttons["Experimentar com um exemplo"])
        // O que ficou para trás aparece na faixa.
        XCTAssertEqual(button(app, "Almoço, 12h30").value as? String, "Sem marca")
        tap(button(app, "Comi, "))
        tap(app.buttons["Agora não"])
        for _ in 1...4 { tap(button(app, "Comi, ")) }
        expect(app.staticTexts["Falta pouco"])
        tap(app.buttons["Tomei todas"])
        expect(app.staticTexts["Só falta a água"])
        expect(app.staticTexts["Calorias · Na meta"])
        tap(app.buttons["Ver resumo do dia"])
        expect(app.staticTexts["Resumo do dia"])
        let water = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Água' AND label CONTAINS '3,5 L abaixo'")).firstMatch
        expect(water)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
        tap(app.buttons["Fechar"])
        expect(app.staticTexts["Só falta a água"])
        let glass = app.buttons["Somar 250 ml de água"]
        expect(glass)
        for _ in 0..<14 { glass.tap() }
        expect(app.staticTexts["Dia completo"])
        expect(app.staticTexts["Proteína, carboidrato e gordura na meta."])
        let completed = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        completed.lifetime = .keepAlways
        add(completed)
    }

    @MainActor func testAddingAndRemovingAVitamin() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Plano"])
        tap(app.buttons["Adicionar vitamina"])
        // O teclado já abre no nome.
        expect(app.keyboards.firstMatch)
        app.typeText("Cafeína\n")
        // O foco passa para a dose; o que for digitado antes disso se perde.
        let isFocused = expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: app.textFields["Dose"])
        wait(for: [isFocused], timeout: 10)
        app.typeText("200 mg\n")
        tap(app.buttons["Pré-treino"])
        tap(app.buttons["Adicionar"])
        expect(app.staticTexts["Pré-treino"])
        tap(app.buttons["Editar"])
        tap(app.buttons["Cafeína, 200 mg"].firstMatch)
        tap(app.buttons["Excluir"])
        XCTAssertTrue(app.buttons["Cafeína, 200 mg"].firstMatch.waitForNonExistence(timeout: 5))
        tap(app.buttons["Pronto"])
    }

    @MainActor func testEditingAMealChangesTheMenu() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Plano"])
        tap(button(app, "Pré-treino, 6h15"))
        tap(app.buttons["Editar refeição"])
        tap(app.buttons["15 minutos mais tarde"])
        tap(app.buttons["Salvar"])
        expect(button(app, "Pré-treino, 6h30"))
    }

    /// Sem um dia do cardápio e com outro prato padrão: o cartão diz em poucas palavras.
    @MainActor func testChoosingTheDaysAndTheDefaultDishOfAMeal() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Plano"])
        tap(button(app, "Almoço, 12h30"))
        tap(app.buttons["Editar refeição"])
        tap(app.buttons["Sábado"])
        tap(app.buttons["Usar Carne com batata-doce como padrão"])
        tap(app.buttons["Salvar"])
        expect(button(app, "Almoço, 12h30 · menos sáb, Carne com batata-doce"))
    }

    /// As vitaminas da refeição mudam só no cardápio dela, e o salvar vira uma versão nova da dieta.
    @MainActor func testChoosingTheVitaminsOfAMealMakesANewVersion() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Plano"])
        XCTAssertFalse(app.buttons["Versões"].exists)
        let before = button(app, "Almoço, 12h30")
        expect(before)
        let listed = before.label.contains("Creatina")
        tap(before)
        tap(app.buttons["Editar refeição"])
        let chip = app.buttons["Creatina"]
        expect(chip)
        let wasOn = chip.isSelected
        XCTAssertEqual(wasOn, listed, "O editor começa com as vitaminas que o cartão mostra")
        let note = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Vira a versão 2'")).firstMatch
        XCTAssertFalse(note.exists, "Sem mudança, não há versão nova")
        tap(chip)
        expect(note)
        tap(app.buttons["Salvar"])
        let lunch = button(app, "Almoço, 12h30")
        expect(lunch)
        XCTAssertEqual(lunch.label.contains("Creatina"), !wasOn)
        tap(app.buttons["Mais opções"])
        tap(app.buttons["Versões"])
        expect(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Versão 2'")).firstMatch)
        expect(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Versão 1, Desde o começo'")).firstMatch)
    }

    /// De qualquer aba, o pedido cresce até virar a Conversa, pronta para escrever ou já ouvindo.
    @MainActor func testTheAskBarOpensTheConversation() {
        let app = openConnected(answer: "Anotado.", speech: "Comi uma maçã")
        tap(app.buttons["Falar com o ChatGPT"])
        let heard = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'maçã'")).firstMatch
        XCTAssertTrue(heard.waitForExistence(timeout: 30))
        tap(app.buttons["Parar e revisar"])
        tap(app.buttons["Hoje"])
        tap(app.buttons["Plano"])
        tap(app.buttons["Peça ou conte"])
        expect(app.buttons["Fechar a Conversa"])
        // Abre mostrando os caminhos: o teclado só sobe com um toque no campo.
        sleep(1)
        XCTAssertFalse(app.keyboards.firstMatch.exists)
    }

    /// O ✦ do cartão leva o pedido pronto para a Conversa.
    @MainActor func testTheSparkleAsksForIdeas() {
        let app = openConnected(answer: "Aqui vão três ideias.")
        tap(app.buttons["Hoje"])
        tap(app.buttons["Pedir ideias ao ChatGPT"])

        expect(app.staticTexts["Três ideias para o café da manhã de hoje, no lugar de ovos com pão"])
        expect(app.staticTexts["Aqui vão três ideias."])
    }

    /// No almoço, o ✦ pergunta antes a proteína, com as que a dieta já usa, e a escolhida vai junto ao ChatGPT.
    @MainActor func testTheSparkleAsksTheProteinForLunch() {
        let app = openConnected(answer: "Três almoços com frango.", hour: "12")
        tap(app.buttons["Hoje"])
        tap(app.buttons["Pedir ideias ao ChatGPT"])

        expect(app.staticTexts["Alguma proteína em mente?"])
        XCTAssertFalse(app.buttons["Com camarão"].exists)
        tap(app.buttons["Com frango"])
        expect(app.staticTexts["Três almoços com frango."])
    }

    @MainActor func testChoosingTheDishAndThePlanOfADay() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Plano"])
        tap(button(app, "Café da manhã, 8h30, Ovos com pão"))
        tap(button(app, "Mingau de aveia"))
        // Um toque fora fecha a folha.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1)).tap()
        expect(button(app, "Café da manhã, 8h30, Mingau de aveia"))

        tap(button(app, "Treino de manhã, "))
        tap(button(app, "Descanso"))
        expect(button(app, "Descanso, "))
    }

    /// Uma dieta de um prato só, no formato que a IA devolve.
    private func diet(notes: String = "[]") -> String {
        """
            {"format":"liferoutine.diet","version":4,
             "notes":\(notes),
             "foods":[{"key":"ovo","name":"Ovo","basis":"per100g","kcal":143,"proteinG":13}],
             "plans":[{"plan":{"name":"Todo dia"},"meals":[
               {"key":"cafe","type":"breakfast","name":"Café da manhã","time":"08:30","days":"daily",
                "options":[{"name":"Ovos mexidos","items":[{"food":"ovo","quantity":100,"unit":"grams"}]}]}]}]}
            """
    }

    @MainActor func testImportingTheAnswerOfTheAI() {
        let app = open(["DIETA_COPIADO": "Aqui está:\n```json\n\(diet())\n```"])
        tap(button(app, "Usar outra IA"))
        tap(app.buttons["Colar resposta"])
        // A conferência mostra o dia, refeição por refeição.
        expect(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "8h30, Café da manhã, Ovos mexidos")).firstMatch)
        tap(app.buttons["Usar esta dieta"])
        expect(app.staticTexts["Ovos mexidos"])
        expect(app.buttons["Comi, 140 kcal"])
    }

    /// A folha que cria a imagem é do iOS, então o teste para na porta dela.
    @MainActor func testCreatingThePhotosOfANewDiet() {
        let dishes = ["Ovos mexidos", "Tapioca com queijo", "Mingau de aveia com banana"].map {
            "{\"name\":\"\($0)\",\"items\":[{\"food\":\"ovo\",\"quantity\":100,\"unit\":\"grams\"}]}"
        }.joined(separator: ",")
        let one = "{\"name\":\"Ovos mexidos\",\"items\":[{\"food\":\"ovo\",\"quantity\":100,\"unit\":\"grams\"}]}"
        let app = open(["DIETA_COPIADO": diet().replacingOccurrences(of: one, with: dishes)])
        tap(button(app, "Usar outra IA"))
        tap(app.buttons["Colar resposta"])
        tap(app.buttons["Completar 3 fotos"])
        expect(app.buttons["Criar 3 fotos"])
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        tap(app.buttons["Usar esta dieta"])
        tap(app.buttons["Plano"])
        tap(app.buttons["Completar 3 fotos"])
        expect(app.buttons["Criar 3 fotos"])
    }

    /// Entra com a conta de mentira e cola a dieta em texto.
    @MainActor private func sendTextToChatGPT(_ app: XCUIApplication) {
        tap(button(app, "Tenho minha dieta"))
        tap(app.buttons["Continuar com ChatGPT"])
        tap(app.buttons["Concordar e entrar"])
        tap(app.buttons["Entendi"])
        tap(button(app, "Colar um texto"))
        app.typeText("Café: 2 ovos")
        tap(app.buttons["Ler com ChatGPT"])
    }

    @MainActor func testReadingTheDietWithChatGPT() {
        let app = open(["DIETA_CHATGPT": diet(notes: "[\"O café estava sem horário. Usei 8h30.\"]")])
        sendTextToChatGPT(app)
        expect(app.staticTexts["O café estava sem horário. Usei 8h30."])
        tap(app.buttons["Pedir uma correção"])
        app.typeText("O café é às 8h30")
        tap(app.buttons["Corrigir com ChatGPT"])
        tap(app.buttons["Usar esta dieta"])
        expect(app.buttons["Comi, 140 kcal"])

        // A conta fica no Plano, e sair dela não mexe na dieta.
        tap(app.buttons["Plano"])
        tap(app.buttons["Mais opções"])
        tap(app.buttons["Conta do ChatGPT"])
        expect(app.staticTexts["voce@email.com, Usando o plano ChatGPT"])
        tap(app.buttons["Desconectar"])
        tap(app.alerts.buttons["Desconectar"])
        tap(app.buttons["Hoje"])
        expect(app.buttons["Comi, 140 kcal"])
    }

    /// Com a dieta de exemplo, entra no ChatGPT. Termina no Plano.
    @MainActor private func openConnected(answer: String, speech: String? = nil, hour: String = "9") -> XCUIApplication {
        var settings = ["DIETA_CHATGPT": answer, "DIETA_HORA": hour]
        settings["DIETA_FALA"] = speech
        let app = open(settings)
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Plano"])
        XCTAssertFalse(app.buttons["Peça ou conte"].exists, "Sem login, não há Conversa")
        tap(app.buttons["Mais opções"])
        tap(app.buttons["Importar dieta"])
        tap(app.buttons["Continuar com ChatGPT"])
        tap(app.buttons["Concordar e entrar"])
        tap(app.buttons["Entendi"])
        tap(app.buttons["Fechar"])
        return app
    }

    /// Abre "Comi outra coisa" no café da manhã.
    @MainActor private func openOtherMeal(answer: String) -> XCUIApplication {
        let app = openConnected(answer: answer)
        tap(app.buttons["Hoje"])
        tap(app.buttons["Outra coisa"])
        tap(button(app, "Comi outra coisa"))
        tap(app.descendants(matching: .any)["O que você comeu"].firstMatch)
        app.typeText("Abacate e coxinha")
        tap(app.buttons["Calcular com ChatGPT"])
        return app
    }

    @MainActor func testCalculatingAnotherMealWithChatGPT() {
        let app = openOtherMeal(answer: """
            {"name":"Abacate com coxinha","items":[
             {"food":"Abacate","quantity":50,"unit":"g","kcal":999,"proteinG":1},
             {"food":"Coxinha","quantity":100,"unit":"g","kcal":280,"proteinG":10}]}
            """)
        // O abacate sai da tabela do app; a coxinha, que não está nela, fica com a conta do ChatGPT.
        expect(app.buttons["Comi, 360 kcal"])
        expect(app.staticTexts["O ChatGPT estimou as quantidades e as calorias de coxinha. As outras vêm da tabela do app."])
        tap(button(app, "Coxinha"))
        tap(app.buttons["Tirar Coxinha"])
        app.navigationBars.buttons.firstMatch.tap()
        tap(app.buttons["Comi, 80 kcal"])
        expect(header(app, "80 de 1.810"))
    }

    /// A fala chega palavra por palavra, sem microfone nem transcrição.
    @MainActor func testSpeakingWithChatGPT() {
        let dish = "{\"name\":\"Tapioca\",\"items\":[{\"food\":\"Coxinha\",\"quantity\":100,\"unit\":\"g\",\"kcal\":280,\"proteinG\":10}]}"
        let app = openConnected(answer: "\(dish)\n---\nVocê está indo bem. Falta pouco para a meta.\n```app\n{\"replies\":[\"Quanto falta?\"]}\n```\n---\nFaltam 300 calorias.", speech: "Quero comer tapioca com queijo no café da manhã\n---\nQuero comer tapioca com queijo no café da manhã")
        tap(app.buttons["Hoje"])
        tap(app.buttons["Outra coisa"])
        tap(button(app, "Comi outra coisa"))
        tap(app.buttons["Falar"])
        XCTAssertTrue(app.buttons["Comi, 280 kcal"].waitForExistence(timeout: 40))
        tap(app.buttons["Fechar"])

        tap(app.buttons["Peça ou conte"])
        tap(app.buttons["Ditar"])
        let heard = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'tapioca com queijo'")).firstMatch
        XCTAssertTrue(heard.waitForExistence(timeout: 40))
        tap(app.buttons["Parar e revisar"])
        expect(app.buttons["Enviar"])
        XCTAssertFalse(app.staticTexts["Você está indo bem. Falta pouco para a meta."].exists)
        tap(app.buttons["Enviar"])
        XCTAssertTrue(app.staticTexts["Você está indo bem. Falta pouco para a meta."].waitForExistence(timeout: 20))
        // O texto revisado segue a conversa habitual.
        tap(app.buttons["Quanto falta?"])
        XCTAssertTrue(app.staticTexts["Faltam 300 calorias."].firstMatch.waitForExistence(timeout: 20))

        tap(app.buttons["Nova conversa"])
        expect(app.buttons["Ditar"])
        expect(button(app, "Contar o que comi"))
        XCTAssertFalse(app.buttons["Nova conversa"].exists)
    }

    @MainActor func testRecordingAnotherMealWithoutThePlan() {
        let app = openOtherMeal(answer: "limite")
        expect(app.staticTexts["Limite de uso atingido"])
        // Sem o plano, vale a comparação com o prato da dieta.
        tap(app.buttons["Mais"])
        tap(app.buttons["Comi, 620 kcal"])
        expect(header(app, "620 de 1.810"))
    }

    /// Uma fruta às 17h, entre o lanche e o jantar.
    @MainActor func testEatingSomethingOutsideThePlan() {
        let app = open(["DIETA_HORA": "17"])
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Comi algo a mais, 17h"])
        tap(app.buttons["Escrever"])
        expect(app.navigationBars["O que você comeu?"])
        tap(app.descendants(matching: .any)["O que você comeu"].firstMatch)
        app.typeText("Pastel")
        XCTAssertFalse(app.buttons["Comi"].isEnabled, "Sem as calorias, não há o que registrar")
        tap(app.textFields["Calorias"])
        app.typeText("250")
        tap(app.buttons["Comi, 250 kcal"])
        expect(header(app, "250 de 1.810"))
        expect(app.staticTexts["17h, você comeu"])
        XCTAssertTrue(app.buttons["17h, Pastel"].isSelected)

        tap(app.buttons["Aumentar Pastel"])
        expect(header(app, "500 de 1.810"))
        tap(app.buttons["Tirar do dia"])
        tap(app.buttons["Desfazer"])
        expect(app.buttons["17h, Pastel"])
        expect(header(app, "500 de 1.810"))
    }

    /// Acabou de almoçar e comeu mais alguma coisa: entra no almoço, e desmarcar o almoço não a apaga.
    @MainActor func testAnExtraJoinsTheMeal() {
        let app = openExtraAfterLunch()
        expect(app.staticTexts["Com o almoço"])
        tap(app.buttons["Escrever ou foto"])
        tap(app.descendants(matching: .any)["O que você comeu"].firstMatch)
        app.typeText("coxinha")
        tap(app.buttons["Calcular com ChatGPT"])
        expect(app.staticTexts["280 kcal"].firstMatch)
        // Fechar a folha não perde a conta: ela espera no cartão.
        tap(app.buttons["Fechar"])
        tap(app.buttons["Comi, 280 kcal"])
        expect(header(app, "890 de 1.810"))
        tap(app.buttons["Coxinha, 13h, 280 kcal"])
        expect(app.buttons["Tirar do dia"])
        tap(app.buttons["Desmarcar"])
        expect(header(app, "280 de 1.810"))
        expect(app.buttons["13h, Coxinha"])
    }

    @MainActor func testSpeakingAnExtra() {
        let app = openExtraAfterLunch()
        tap(app.buttons["Falar"])
        XCTAssertTrue(app.buttons["Comi, 280 kcal"].waitForExistence(timeout: 40))
        tap(app.buttons["Comi, 280 kcal"])
        expect(header(app, "890 de 1.810"))
    }

    /// Às 13h, com o almoço marcado e o "+" aberto.
    @MainActor private func openExtraAfterLunch() -> XCUIApplication {
        let app = openConnected(
            answer: #"{"name":"Coxinha","items":[{"food":"Coxinha","quantity":100,"unit":"g","kcal":280,"proteinG":10}]}"#,
            speech: "Comi uma coxinha", hour: "13")
        tap(app.buttons["Hoje"])
        tap(app.buttons["Comi, 610 kcal"])
        tap(app.buttons["Agora não"])
        tap(app.buttons["Comi algo a mais, 13h"])
        return app
    }

    @MainActor func testChangingADishInTheConversation() {
        let proposal = """
            Que tal **abacate** no almoço?
            ```app
            {"changes":[{"plan":"plan-1","meal":"plan-1/3-almoco","dish":{"name":"Abacate puro","items":[
             {"food":"Abacate","quantity":100,"unit":"g","kcal":1,"proteinG":1}]}}],"replies":["Outra ideia"]}
            ```
            """
        let app = openConnected(answer: """
            Seu **café** seguiu o plano.
            ```app
            {"week":"Café da manhã","replies":["Quero trocar o almoço"]}
            ```
            ---
            \(proposal)
            """)
        tap(app.buttons["Hoje"])
        tap(app.buttons["Comi, 410 kcal"])
        tap(app.buttons["Agora não"])
        tap(app.buttons["Peça ou conte"])
        tap(button(app, "Como foi minha semana?"))
        expect(app.staticTexts["Seu café seguiu o plano."])
        expect(app.staticTexts["1 no plano, 6 sem marca"])
        tap(app.buttons["Quero trocar o almoço"])
        expect(app.staticTexts["Abacate puro"])
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'changes'")).firstMatch.exists)

        // Aceitar, desfazer e servir só hoje.
        tap(app.buttons["Usar no cardápio"])
        // O prato novo não tem foto: ela sai dali mesmo.
        expect(app.buttons["Criar a foto"])
        tap(app.buttons["Desfazer"])
        XCTAssertFalse(app.buttons["Criar a foto"].exists)
        tap(app.buttons["Trocar só hoje"])
        expect(app.staticTexts["Só hoje"])
        tap(app.buttons["Hoje"])
        tap(button(app, "Almoço, 12h30, Abacate puro"))
        expect(app.buttons["Comi, 160 kcal"])

        // A conversa continua lá, e o prato de sempre também.
        tap(app.buttons["Peça ou conte"])
        tap(app.buttons["Desfazer"])
        expect(app.buttons["Usar no cardápio"])
        tap(app.buttons["Hoje"])
        expect(button(app, "Almoço, 12h30, Frango com arroz"))
    }

    @MainActor func testExploringFromChatAndMakingANewDefault() {
        let app = openConnected(answer: "Resposta inesperada")
        tap(app.buttons["Peça ou conte"])
        tap(app.buttons["Criar uma dieta"])
        expect(app.buttons["Perder gordura"])
        tap(app.buttons["Fechar"])
        tap(app.buttons["Explorar pratos"])
        tap(app.buttons["Próximo prato"])
        tap(app.buttons["Ver ingredientes e porções"])
        tap(app.buttons["Ocultar ingredientes"])
        tap(app.buttons["Comparar com o meu prato"])
        tap(app.buttons["Tornar o prato de sempre"])
        tap(app.buttons["Confirmar prato de sempre"])
        expect(app.buttons["Desfazer: Mingau de aveia"])
        tap(app.buttons["Fechar"])
        tap(app.buttons["Hoje"])
        expect(button(app, "Café da manhã, "))
        expect(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Mingau de aveia'")).firstMatch)
        XCTAssertFalse(app.staticTexts["Resposta inesperada"].exists)
    }

    @MainActor func testConversationStartsWithTheCurrentMeal() {
        let app = openConnected(answer: "Resposta inesperada")
        tap(app.buttons["Hoje"])
        tap(app.buttons["Comi, 410 kcal"])
        tap(app.buttons["Agora não"])
        tap(app.buttons["Peça ou conte"])
        // "Explorar pratos" abre a refeição da vez.
        let lunch = app.buttons["Explorar pratos"]
        expect(lunch)
        // Sem água marcada às 9h, a Conversa abre com o que o app notou.
        expect(button(app, "Nenhuma água marcada hoje"))
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
        tap(lunch)
        expect(app.staticTexts["Frango com arroz"])
        tap(app.buttons["Próximo prato"])
        expect(app.staticTexts["Carne com batata-doce"])
        let gallery = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        gallery.lifetime = .keepAlways
        add(gallery)
        tap(app.buttons["Comparar com o meu prato"])
        expect(app.buttons["Confirmar troca de hoje"])
        let comparison = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        comparison.lifetime = .keepAlways
        add(comparison)
        tap(app.buttons["Confirmar troca de hoje"])
        tap(app.buttons["Desfazer: Carne com batata-doce"])
        tap(app.buttons["Fechar"])
        tap(button(app, "Hoje, Ver resumo"))
        expect(app.buttons["Calorias"])
        XCTAssertEqual(app.buttons["Calorias"].value as? String, "410 kcal de 1.810 kcal")
        XCTAssertFalse(app.staticTexts["Resposta inesperada"].exists)
    }

    @MainActor func testExploringYesterdayWithoutAChatGPTCard() {
        func capture() {
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.lifetime = .keepAlways
            add(shot)
        }
        let app = openConnected(answer: "Resposta sem cartão")
        tap(app.buttons["Hoje"])
        tap(app.buttons["Quarta, 16"])
        tap(app.buttons["Terça, dia 15"])
        tap(app.buttons["Marcar"])
        tap(button(app, "Comi, "))
        tap(app.buttons["Agora não"])
        tap(button(app, "Comi, "))
        tap(button(app, "Comi, "))
        tap(button(app, "Comi, "))
        tap(app.buttons["Voltar para hoje"])
        tap(app.buttons["Peça ou conte"])
        tap(button(app, "Como foi meu dia ontem?"))
        expect(app.staticTexts["Ontem"])
        XCTAssertEqual(app.buttons["Calorias"].value as? String, "1.770 kcal de 1.770 kcal")
        capture()
        tap(app.buttons["Ver por refeição"])
        tap(app.buttons["Proteína"])
        expect(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Mingau de aveia' AND label CONTAINS '32 g'")).firstMatch)
        XCTAssertTrue(app.buttons["Proteína"].isSelected)
        capture()
        tap(app.buttons["Voltar ao resumo"])
        expect(app.buttons["Ver por refeição"])
        XCTAssertFalse(app.staticTexts["Resposta sem cartão"].exists)
    }

    /// Perguntar sobre um dia mostra o cartão dele, com os números do registro.
    @MainActor func testSeeingTheDayTheWeekAndTheMenuInTheConversation() {
        let app = openConnected(answer: """
            O dia começou bem.
            ```app
            {"day":{"date":"2026-12-16"},"replies":["E a semana?"]}
            ```
            ---
            Só hoje tem marca.
            ```app
            {"days":{"measure":"calories","count":7},"replies":["O que tem no almoço?"]}
            ```
            ---
            Três opções.
            ```app
            {"menu":{"plan":"plan-1","meal":"plan-1/3-almoco"}}
            ```
            """)
        tap(app.buttons["Hoje"])
        tap(app.buttons["Comi, 410 kcal"])
        tap(app.buttons["Agora não"])
        tap(app.buttons["Peça ou conte"])
        tap(button(app, "Como foi minha semana?"))
        let calories = app.buttons["Calorias"]
        expect(calories)
        XCTAssertEqual(calories.value as? String, "410 kcal de 1.810 kcal")
        // Tocar numa medida mostra de onde ela veio.
        let dish = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Ovos com pão' AND label CONTAINS '410 kcal'")).firstMatch
        tap(app.buttons["Café da manhã, Ovos com pão, 410 kcal"])
        expect(dish)
        XCTAssertTrue(calories.isSelected)

        tap(app.buttons["E a semana?"])
        tap(app.buttons["Terça, dia 15"])
        expect(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Sem marca' AND label CONTAINS 'terça'")).firstMatch)
        tap(app.buttons["Quarta, dia 16"])
        expect(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'kcal, hoje'")).firstMatch)
        tap(app.buttons["O que tem no almoço?"])
        expect(app.staticTexts["Frango com arroz"])
        tap(app.buttons["Ver em lista"])
        expect(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Frango com arroz' AND label CONTAINS 'kcal'")).firstMatch)
    }

    /// "Comi um pastel" na Conversa: confere, muda a hora se quiser, e entra em Hoje.
    @MainActor func testTellingWhatWasEatenInTheConversation() {
        let app = openConnected(answer: """
            Um **pastel** às 16h30 e o almoço do plano.
            ```app
            {"ate":[{"time":"16:30","dish":{"name":"Pastel","items":[{"food":"Pastel","quantity":90,"unit":"g","kcal":250,"proteinG":8}]}},
             {"meal":"plan-1/3-almoco"}]}
            ```
            """, hour: "17")
        tap(app.buttons["Peça ou conte"])
        tap(button(app, "Contar o que comi"))
        app.typeText("um pastel e o almoço")
        tap(app.buttons["Enviar"])
        tap(app.buttons["Comi: Pastel"])
        expect(app.staticTexts["Em Hoje, 16h30"])
        tap(app.buttons["Comi: Frango com arroz"])
        expect(app.staticTexts["Em Hoje, 12h30"])
        tap(app.buttons["Desfazer: Frango com arroz"])
        expect(app.buttons["Comi: Frango com arroz"])
        tap(app.buttons["Hoje"])
        expect(header(app, "250 de 1.810"))
        expect(app.buttons["16h30, Pastel"])
    }

    @MainActor func testAddingOptionsInTheConversationAndFollowingTheMacros() {
        let app = openConnected(answer: """
            Duas ideias para o **almoço**:
            ```app
            {"options":{"meals":[{"plan":"plan-1","meal":"plan-1/3-almoco"}],"dishes":[
             {"name":"Abacate puro","why":"Gordura boa para segurar a fome","items":[{"food":"Abacate","quantity":100,"unit":"g","kcal":1,"proteinG":1}]},
             {"name":"Coxinha","items":[{"food":"Coxinha","quantity":100,"unit":"g","kcal":280,"proteinG":10}]}]}}
            ```
            """)
        tap(app.buttons["Peça ou conte"])
        tap(button(app, "Ter mais opções"))
        app.typeText("almoço")
        tap(app.buttons["Enviar"])
        expect(app.staticTexts["Gordura boa para segurar a fome"])
        func saveOption() {
            tap(app.buttons["Comparar com o meu prato"])
            tap(app.buttons["Adicionar às opções"])
            tap(app.buttons["Confirmar adição"])
        }
        saveOption()
        expect(app.buttons["Desfazer: Abacate puro"])
        expect(app.buttons["Criar a foto"])
        tap(app.buttons["Próximo prato"])
        expect(app.staticTexts["Coxinha"])
        saveOption()
        tap(app.buttons["Desfazer: Coxinha"])
        expect(app.buttons["Comparar com o meu prato"])

        // O prato de sempre continua, e o novo aparece ao lado dele.
        tap(app.buttons["Hoje"])
        tap(button(app, "Almoço, 12h30, Frango com arroz"))
        // Depois de escrever na Conversa, o iOS deixa uma janela invisível do teclado: o toque passa por ela, mas o teste a vê por cima.
        expect(app.buttons["Outra coisa"])
        app.buttons["Outra coisa"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        expect(button(app, "Abacate puro"))
        XCTAssertFalse(button(app, "Coxinha").exists)
        tap(button(app, "Abacate puro"))
        tap(app.buttons["Comi, 160 kcal"])
        tap(app.buttons["Agora não"])
        // Os macros só aparecem com um toque nas calorias, e outro, em qualquer lugar, esconde.
        let macros = app.descendants(matching: .any)["Proteína"].firstMatch
        expect(header(app, "160 de 1.810"))
        XCTAssertFalse(macros.exists)
        tap(header(app, "160 de 1.810"))
        expect(macros)
        tap(app.buttons["Fechar calorias"])
        XCTAssertTrue(macros.waitForNonExistence(timeout: 5))
        tap(app.buttons["Plano"])
        expect(app.buttons.matching(NSPredicate(format: "label CONTAINS 'de carboidrato'")).firstMatch)
    }

    /// Segurar o microfone dita; soltar envia, sem tocar em mais nada.
    @MainActor func testHoldingTheMicSendsOnRelease() {
        let app = openConnected(answer: """
            ```app
            {"ate":[{"dish":{"name":"Ovos com pão francês","items":[{"food":"Ovo cozido","quantity":2,"unit":"ovos","kcal":156,"proteinG":12},
             {"food":"Pão francês","quantity":1,"unit":"unidade","kcal":140,"proteinG":4}]}}]}
            ```
            """, speech: "Comi dois ovos e um pão francês")
        tap(app.buttons["Peça ou conte"])
        expect(app.buttons["Ditar"])
        app.buttons["Ditar"].press(forDuration: 4)
        XCTAssertTrue(app.buttons["Comi: Ovos com pão francês"].waitForExistence(timeout: 30))
    }

    @MainActor func testDictationNeverConfirmsOrSendsOnSilence() {
        let app = openConnected(answer: """
            ```app
            {"ate":[{"dish":{"name":"Ovos com pão francês","items":[{"food":"Ovo cozido","quantity":2,"unit":"ovos","kcal":156,"proteinG":12},
             {"food":"Pão francês","quantity":1,"unit":"unidade","kcal":140,"proteinG":4}]}}]}
            ```
            """, speech: "Comi dois ovos e um pão francês\n---\nPode confirmar")
        tap(app.buttons["Peça ou conte"])
        tap(app.buttons["Ditar"])
        expect(app.descendants(matching: .any)["Transcrevendo"].firstMatch)
        expect(app.staticTexts["Comi dois ovos e um pão francês"])
        let send = app.buttons["Enviar"].frame
        let tab = app.buttons["Fechar a Conversa"].frame
        let live = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        live.lifetime = .keepAlways
        add(live)
        // O silêncio não encerra: quem para é a pessoa, no ■.
        sleep(7)
        expect(app.buttons["Parar e revisar"])
        XCTAssertFalse(app.buttons["Comi: Ovos com pão francês"].exists)
        tap(app.buttons["Parar e revisar"])
        expect(app.buttons["Ditar mais"])
        XCTAssertFalse(app.buttons["Comi: Ovos com pão francês"].exists)
        XCTAssertEqual(app.buttons["Enviar"].frame.midX, send.midX, accuracy: 2)
        XCTAssertEqual(app.buttons["Fechar a Conversa"].frame.midY, tab.midY, accuracy: 2)
        let ready = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        ready.lifetime = .keepAlways
        add(ready)
        tap(app.buttons["Enviar"])
        expect(app.buttons["Comi: Ovos com pão francês"])
        tap(app.buttons["Ditar"])
        expect(app.staticTexts["Pode confirmar"])
        tap(app.buttons["Parar e revisar"])
        expect(app.buttons["Enviar"])
        expect(app.buttons["Comi: Ovos com pão francês"])
        XCTAssertFalse(app.staticTexts["Em Hoje, 9h"].exists)
        let review = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        review.lifetime = .keepAlways
        add(review)
    }

    /// O ↑ da barra de gravação para de ouvir e envia de uma vez, sem revisar.
    @MainActor func testSendingStraightFromTheRecordingBar() {
        let app = openConnected(answer: "Recebi a mensagem.", speech: "Quanto falta hoje")
        tap(app.buttons["Peça ou conte"])
        tap(app.buttons["Ditar"])
        expect(app.staticTexts["Quanto falta hoje"])
        tap(app.buttons["Enviar"])
        expect(app.staticTexts["Recebi a mensagem."])
    }

    @MainActor func testCancelAndAppendDictation() {
        let app = openConnected(answer: "Recebi a mensagem.", speech: "um pão\n---\ndois ovos")
        tap(app.buttons["Peça ou conte"])
        tap(button(app, "Contar o que comi"))
        tap(app.buttons["Ditar mais"])
        expect(app.staticTexts["Comi um pão"])
        tap(app.buttons["Cancelar ditado"])
        tap(app.buttons["Ditar mais"])
        expect(app.staticTexts["Comi dois ovos"])
        tap(app.buttons["Parar e revisar"])
        expect(app.buttons["Enviar"])
        let field = app.descendants(matching: .any).matching(NSPredicate(format: "value == 'Comi dois ovos'")).firstMatch
        tap(field)
        app.typeText(" hoje")
        XCTAssertFalse(app.staticTexts["Recebi a mensagem."].exists)
        tap(app.buttons["Enviar"])
        expect(app.staticTexts["Recebi a mensagem."])
        expect(app.staticTexts["Comi dois ovos hoje"])
    }

    /// A internet cai no meio: dá para usar outra aba, voltar e continuar de onde parou.
    @MainActor func testContinuingADietAfterTheConnectionDrops() {
        let whole = diet()
        let cut = whole.index(whole.startIndex, offsetBy: whole.count * 2 / 3)
        let app = openConnected(answer: """
            Posso refazer a dieta assim.
            ```app
            {"adjust":"Tirar o lanche da tarde"}
            ```
            ---
            \(whole[..<cut])queda
            ---
            \(whole)
            """)
        tap(app.buttons["Peça ou conte"])
        tap(button(app, "Trocar uma refeição"))
        app.typeText("o lanche")
        tap(app.buttons["Enviar"])
        tap(app.buttons["Montar a dieta nova"])
        expect(app.staticTexts["Sem conexão"])
        tap(app.buttons["Hoje"])
        tap(button(app, "Tirar o lanche da tarde"))
        tap(button(app, "Continuar").exists ? app.buttons["Continuar"] : app.buttons["Tentar de novo"])
        tap(app.buttons["Ver a dieta nova"])
        tap(app.buttons["Voltar à conversa"])
        expect(app.buttons["Ver a dieta nova"])
    }

    @MainActor func testAskingForABiggerChangeInTheConversation() {
        let app = openConnected(answer: """
            Posso refazer a dieta assim.
            ```app
            {"adjust":"Tirar o lanche da tarde"}
            ```
            ---
            \(diet())
            """)
        tap(app.buttons["Peça ou conte"])
        tap(button(app, "Trocar uma refeição"))
        app.typeText("o lanche")
        tap(app.buttons["Enviar"])
        tap(app.buttons["Montar a dieta nova"])
        tap(app.buttons["Ver a dieta nova"])
        tap(app.buttons["Usar esta dieta"])
        tap(app.alerts.buttons["Trocar"])
        expect(app.staticTexts["Em uso"])
        tap(app.buttons["Hoje"])
        expect(app.buttons["Comi, 140 kcal"])
    }

    /// Da primeira tela direto para as perguntas: sem conta, a entrada vem antes.
    @MainActor func testStartingFromScratchOnTheWelcomeScreen() {
        let app = open(["DIETA_CHATGPT": diet()])
        tap(button(app, "Montar do zero"))
        tap(app.buttons["Continuar com ChatGPT"])
        tap(app.buttons["Concordar e entrar"])
        tap(app.buttons["Entendi"])
        expect(app.buttons["Perder gordura"])
    }

    @MainActor func testBuildingADietFromScratch() {
        let app = open(["DIETA_CHATGPT": diet(notes: "[\"Usei 2.100 kcal.\"]")])
        tap(button(app, "Tenho minha dieta"))
        tap(app.buttons["Continuar com ChatGPT"])
        tap(app.buttons["Concordar e entrar"])
        tap(app.buttons["Entendi"])
        // A primeira tela continua por trás, com um botão de mesmo nome.
        tap(button(app, "Montar do zero, Com seis"))
        tap(app.buttons["Perder gordura"])
        tap(app.buttons["Homem"])
        for (field, value) in [("Idade, em anos", "40"), ("Altura, em cm", "178"), ("Peso, em kg", "82")] {
            tap(app.textFields[field])
            app.textFields[field].typeText(value)
        }
        tap(app.buttons["Continuar"])
        expect(app.staticTexts["Homem, 40 anos, 178 cm, 82 kg"])
        tap(app.buttons["Segunda"])
        tap(app.buttons["Quarta"])
        tap(app.buttons["Manhã"])
        tap(app.buttons["Continuar"])
        expect(app.staticTexts["Segunda e quarta, de manhã"])
        tap(app.buttons["Continuar"])
        tap(app.buttons["Como de tudo"])
        tap(app.buttons["Nada disso"])
        expect(app.staticTexts["Usei 2.100 kcal."])
        tap(app.buttons["Usar esta dieta"])
        expect(app.buttons["Comi, 140 kcal"])
    }

    @MainActor func testReachingTheLimitOfThePlan() {
        let app = open(["DIETA_CHATGPT": "limite"])
        sendTextToChatGPT(app)
        expect(app.staticTexts["Limite de uso atingido"])
        // Sem o plano, ainda dá para trazer a dieta por outra IA. A primeira tela continua por trás, com um botão de mesmo nome.
        tap(button(app, "Usar outra IA, Para"))
        expect(app.buttons["Copiar pedido"])
    }

    /// No simulador não há câmera: o código entra escrito.
    @MainActor func testAddingAFoodByBarcode() {
        let app = open(["DIETA_PRODUTO": """
            {"product":{"product_name":"Biscoito de teste","product_quantity_unit":"g","serving_quantity":30,
             "serving_quantity_unit":"g","nutriments":{"energy-kcal_100g":400,"proteins_100g":10}}}
            """])
        tap(app.buttons["Experimentar com um exemplo"])
        let openFoods = {
            self.tap(app.buttons["Outra coisa"])
            self.tap(self.button(app, "Comi outra coisa"))
            self.tap(app.buttons["Montar com alimentos"])
        }
        openFoods()
        tap(app.buttons["Ler código de barras"])
        let code = app.textFields["Ou escreva os números do código"]
        tap(code)
        code.typeText("7891000100103")
        tap(app.buttons["Buscar produto"])
        expect(app.navigationBars["Confira o alimento"])
        XCTAssertEqual(app.textFields["Calorias"].value as? String, "120")
        let amount = app.textFields["Quantidade"]
        tap(amount)
        amount.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "60 g")
        XCTAssertEqual(app.textFields["Calorias"].value as? String, "240")
        tap(app.buttons["Adicionar"])
        expect(button(app, "Biscoito de teste, 60 g, 240 kcal"))
        tap(app.buttons["Pronto"])
        tap(app.buttons["Registrar"])

        // Fica nos alimentos da pessoa, mesmo sem estar na dieta.
        app.terminate()
        app.launch()
        // Com o café da manhã marcado, o app abre no almoço.
        expect(app.staticTexts["Almoço, 12h30"])
        openFoods()
        expect(button(app, "Biscoito de teste, 60 g, 240 kcal"))
    }

    @MainActor func testChoosingReminders() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons["Comi, 410 kcal"])
        tap(app.buttons["Ao vivo: Fica até você marcar"])
        XCTAssertTrue(app.buttons["Ao vivo: Fica até você marcar"].isSelected)
        tap(app.buttons["Agora não"])

        let settings = {
            self.tap(app.buttons["Plano"])
            self.tap(app.buttons["Mais opções"])
            self.tap(app.buttons["Lembretes"])
        }
        settings()
        let all = app.switches["Lembretes"]
        expect(all)
        XCTAssertEqual(all.value as? String, "0")
        XCTAssertFalse(app.buttons["15 min antes"].exists)
    }








    /// O canto da foto abre tudo sobre o prato; a porção refaz as contas e vale para o dia.
    @MainActor func testTheDishSheetShowsIngredientsAndPortions() {
        let app = open()
        tap(app.buttons["Experimentar com um exemplo"])
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Ver ingredientes e nutrientes'")).firstMatch)
        expect(app.staticTexts["INGREDIENTES"])
        tap(app.buttons["1½ porção"])
        expect(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '614 kcal'")).firstMatch)
        tap(app.buttons["Fechar"])
        // A porção vale para o dia: o cartão e o "Comi" já contam com ela.
        expect(app.buttons["Comi, 610 kcal"])
        tap(app.buttons["Comi, 610 kcal"])
        tap(app.buttons["Agora não"])
        expect(header(app, "610 de 1.810"))
    }

    /// Tirar pratos de uma refeição é uma mudança pequena: o cartão aparece na hora, sem refazer a dieta.
    @MainActor func testTakingADishOutOfAMealInTheConversation() {
        let app = openConnected(answer: """
            Sai a **carne**; fica o frango.
            ```app
            {"changes":[{"plan":"plan-1","meal":"plan-1/3-almoco","removes":["Carne com batata-doce"]}]}
            ```
            """)
        tap(app.buttons["Peça ou conte"])
        tap(app.textFields["Pergunte ou peça"].exists ? app.textFields["Pergunte ou peça"] : app.textViews.firstMatch)
        app.typeText("tira a carne do almoço")
        tap(app.buttons["Enviar"])
        expect(app.descendants(matching: .any)["Sai Carne com batata-doce"])
        XCTAssertFalse(app.buttons["Montar a dieta nova"].exists)
        tap(app.buttons["Usar no cardápio"])
        expect(app.staticTexts["No cardápio"])
        // Só sai um prato: não há foto a criar.
        XCTAssertFalse(app.buttons["Criar a foto"].exists)
    }
}
