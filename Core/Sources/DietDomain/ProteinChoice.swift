import Foundation

/// As proteínas que a pessoa já come, para perguntar com qual ela quer o almoço ou o jantar antes de sugerir pratos.
///
/// Sai da própria dieta: o que está nela é o que a pessoa costuma ter em casa. Assim a Conversa não sugere camarão a quem
/// nunca come camarão.
public enum ProteinChoice {
    /// Quantas aparecem de uma vez, além de "Tanto faz".
    public static let limit = 4

    /// As famílias, das mais comuns nesta refeição para as do resto da dieta. Vazia quando a dieta não diz nada.
    public static func families(for meal: Meal, in diet: Diet) -> [String] {
        var counts: [String: (meal: Int, all: Int, first: Int)] = [:]
        func count(_ option: MealOption, inMeal: Bool) {
            // Na ordem dos alimentos do prato, sem contar duas vezes a mesma família.
            var seen: Set<String> = []
            for family in option.items.compactMap({ Self.family(of: $0.name) }) where seen.insert(family).inserted {
                var value = counts[family] ?? (0, 0, counts.count)
                if inMeal { value.meal += 1 }
                value.all += 1
                counts[family] = value
            }
        }
        meal.options.forEach { count($0, inMeal: true) }
        let main: Set<MealType> = [.lunch, .dinner, .custom]
        for plan in diet.plans {
            for other in plan.meals where other.id != meal.id && main.contains(other.type) {
                other.options.forEach { count($0, inMeal: false) }
            }
        }
        return counts.sorted { a, b in
            if a.value.meal != b.value.meal { return a.value.meal > b.value.meal }
            if a.value.all != b.value.all { return a.value.all > b.value.all }
            return a.value.first < b.value.first
        }
        .prefix(limit).map(\.key)
    }

    /// Só para as refeições de prato principal.
    public static func asks(about meal: Meal) -> Bool { [.lunch, .dinner].contains(meal.type) }

    /// A família de um alimento, como a pessoa diria: "Frango", "Carne", "Peixe".
    static func family(of food: String) -> String? {
        let name = " " + food.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .init(identifier: "pt_BR")) + " "
        return table.first { entry in entry.words.contains { name.contains($0) } }?.family
    }

    /// Na ordem em que vale conferir: "atum" antes de "peixe", "ovo" com espaço para não pegar "ovomaltine".
    private static let table: [(family: String, words: [String])] = [
        ("Frango", ["frango", "peito de frango", "sobrecoxa", "coxa de frango", "galinha", "chester"]),
        ("Peru", [" peru "]),
        ("Atum", ["atum"]),
        ("Sardinha", ["sardinha"]),
        ("Camarão", ["camarao"]),
        ("Peixe", ["peixe", "tilapia", "salmao", "merluza", "pescada", "bacalhau", "linguado", "robalo", "saint peter", "truta", "cacao "]),
        ("Porco", ["porco", "suino", "lombo", "pernil", "bisteca", "linguica", "costelinha"]),
        ("Carne", [
            "carne", "patinho", "alcatra", "acem", "musculo", "file mignon", "contrafile", "maminha", "picanha", "fraldinha",
            "coxao", "cupim", "costela", "hamburguer", "almondega", "figado", "bife",
        ]),
        ("Ovos", [" ovo ", " ovos ", "omelete", "clara de ovo", "claras"]),
        ("Tofu", ["tofu"]),
        ("Grão-de-bico", ["grao-de-bico", "grao de bico"]),
        ("Lentilha", ["lentilha"]),
    ]
}
