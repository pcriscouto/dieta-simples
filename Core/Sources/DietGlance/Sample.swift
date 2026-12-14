import DietDomain
import Foundation

extension Glance {
    /// O exemplo da galeria de widgets, sempre com o almoço como a refeição da vez.
    public static func sample(on date: Date = .now) -> Glance {
        let meal = { (id: String, name: String, minutes: Int, dish: String, symbol: String, state: Meal.State) in
            Meal(id: id, name: name, minutes: minutes, dish: dish, symbol: symbol, state: state)
        }
        let day = Day(
            key: CalendarDay(date, calendar: .local).key,
            meals: [
                meal("a", "Café da manhã", 510, "Ovos com pão", "cup.and.saucer", .eaten),
                meal("b", "Lanche da manhã", 630, "Iogurte com aveia", "carrot", .eaten),
                meal("c", "Almoço", 750, "Frango com arroz", "fork.knife", .open),
                meal("d", "Lanche", 960, "Banana com aveia", "carrot", .open),
                meal("e", "Jantar", 1170, "Omelete com salada", "moon", .open),
            ],
            turns: [Turn(from: 0, meal: 2)],
            vitamins: [
                DoseGroup(
                    meal: "Almoço", minutes: 750,
                    doses: [Dose(id: "a", name: "Vitamina D3", isTaken: false), Dose(id: "b", name: "Ômega 3", isTaken: false)])
            ],
            waterMl: 1250, waterGoalMl: 3000)
        return Glance(days: [day])
    }
}
