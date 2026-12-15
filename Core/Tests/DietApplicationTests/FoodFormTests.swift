import DietDomain
import DietExchange
import Foundation
import Testing

@testable import DietApplication

@MainActor final class FoodFormTests {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    let code = Barcode("7891000100103")!

    deinit { try? FileManager.default.removeItem(at: folder) }

    private func open(_ answer: String?) -> AppModel {
        AppModel(folder: folder, fetchProduct: { _ in
            guard let answer else { throw URLError(.notConnectedToInternet) }
            return Data(answer.utf8)
        })
    }

    static let milk = """
        {"status":1,"product":{"product_name":"Leite  condensado","brands":"Nestlé, Moça","product_quantity_unit":"g",
         "serving_quantity":"20","serving_quantity_unit":"g","nutrition_data_per":"100g",
         "nutriments":{"energy-kcal_100g":325,"proteins_100g":"7","energy-kcal_unit":"kcal"}}}
        """

    @Test func barcodesAreChecked() {
        #expect(Barcode("7891000100103") != nil)
        #expect(Barcode("7 891000 100103") == code)
        #expect(Barcode("036000291452")?.digits == "0036000291452")
        #expect(Barcode("96385074") != nil)
        for wrong in ["7891000100104", "789100010010", "", "0000000000000", "78910001001٠3"] { #expect(Barcode(wrong) == nil) }
    }

    @Test func aProductFillsTheFormInTheServingOfTheLabel() async {
        let form = await open(Self.milk).foodForm(for: code)
        #expect(form.origin == .found && form.name == "Leite condensado Nestlé")
        #expect([form.amount, form.kcal, form.protein] == ["20 g", "65", "1,4"])
    }

    @Test func numbersFollowTheAmount() async {
        var form = await open(Self.milk).foodForm(for: code)
        // Como quem apaga e escreve, letra por letra.
        for text in ["20 ", "2", "", "4", "40", "40 ", "40 g"] { form.write(amount: text) }
        #expect([form.kcal, form.protein] == ["130", "2,8"])
        // Mais de mil sem o ponto, que o campo leria como 1,3.
        form.write(amount: "400 g")
        #expect(form.kcal == "1300" && form.food?.kcal == 1300)
        // Em outra medida, só a pessoa sabe.
        form.write(amount: "1 lata")
        #expect(form.kcal.isEmpty && form.food == nil)
        form.write(kcal: "1200")
        form.write(amount: "2 latas")
        #expect(form.kcal == "2400")
    }

    @Test func aCorrectionIsWorthForTheNextAmounts() async {
        var form = await open(Self.milk).foodForm(for: code)
        form.write(kcal: "60")
        form.write(amount: "40 g")
        #expect([form.kcal, form.protein] == ["120", "2,8"])
        // O que foi escrito à mão não é recalculado.
        var typed = FoodForm(name: "Bolo")
        typed.write(amount: "30 g")
        typed.write(kcal: "120")
        typed.write(amount: "40 g")
        #expect(typed.food == FoodPortion(name: "Bolo", amount: Amount("40 g"), kcal: 120, proteinG: 0))
    }

    @Test func missingOrImpossibleNumbersStayBlank() async {
        let wrong = Self.milk.replacing("325", with: "3250").replacing("\"7\"", with: "\"\"")
        let form = await open(wrong).foodForm(for: code)
        #expect(form.origin == .incomplete && form.kcal.isEmpty && form.protein.isEmpty && form.food == nil)
        let kilojoules = Self.milk.replacing("\"energy-kcal_100g\":325", with: "\"energy-kj_100g\":1360")
        #expect(await open(kilojoules).foodForm(for: code).kcal == "65")
        // Porção em ml com números por 100 g: vale 100 g.
        let mixed = Self.milk.replacing("\"serving_quantity_unit\":\"g\"", with: "\"serving_quantity_unit\":\"ml\"")
        #expect(await open(mixed).foodForm(for: code).amount == "100 g")
    }

    @Test func liquidsAreInMilliliters() async {
        let soda = """
            {"product":{"product_name_pt":"Refrigerante Coca-Cola","brands":"Coca-Cola","product_quantity_unit":"ml",
             "serving_quantity":350,"serving_quantity_unit":"ml","nutriments":{"energy-kcal_100g":44,"proteins_100g":0}}}
            """
        let form = await open(soda).foodForm(for: code)
        #expect([form.name, form.amount, form.kcal, form.protein] == ["Refrigerante Coca-Cola", "350 ml", "154", "0"])
    }

    @Test func unknownIsNotTheSameAsOffline() async {
        #expect(await open("{\"status\":0}").foodForm(for: code).origin == .unknown)
        #expect(await open(nil).foodForm(for: code).origin == .offline)
        #expect(await open("<html>").foodForm(for: code).origin == .offline)
    }

    @Test func whatWasCheckedIsRememberedWithoutInternet() async throws {
        let model = open(nil)
        model.edit("") { $0.use(.example, today: $1) }
        let food = FoodPortion(name: "Iogurte da feira", amount: Amount("170 g"), kcal: 100, proteinG: 9)
        model.edit("") { diary, _ in diary.remember(food, code: self.code) }
        model.flush()

        let again = open(nil)
        let form = await again.foodForm(for: code)
        #expect(form.origin == .known && form.food == food)
        #expect(FoodCatalog.search("iogurte da", in: FoodCatalog.foods(of: again.diet, created: again.diary.createdFoods)) == [food])

        // O mesmo código substitui, e outro código com o mesmo nome não apaga o primeiro.
        var fixed = food
        fixed.kcal = 110
        again.edit("") { diary, _ in diary.remember(fixed, code: self.code) }
        again.edit("") { diary, _ in diary.remember(food, code: Barcode("7894900011517")) }
        again.edit("") { diary, _ in diary.remember(food) }
        #expect(again.diary.createdFood(code) == fixed && again.diary.createdFoods.count == 3)
        again.edit("") { diary, _ in diary.remember(food) }
        #expect(again.diary.createdFoods.count == 3)
        again.edit("") { diary, _ in diary.forgetFood(named: food.name) }
        #expect(again.diary.createdFoods.isEmpty)
    }
}
