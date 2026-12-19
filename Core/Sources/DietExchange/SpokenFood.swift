import DietDomain
import Foundation

/// Uma comida reconhecida no meio da fala, sem perguntar a ninguém: "2 ovos". Só serve para mostrar que foi entendida; a conta
/// é da resposta do ChatGPT.
public struct SpokenFood: Equatable, Sendable {
    public let label: String
    public let emoji: String
    /// As palavras da fala que são dela, para destacar.
    public let words: Range<Int>
    let key: String

    /// As palavras de uma fala, como aparecem na tela.
    public static func words(of text: String) -> [String] { text.split(whereSeparator: \.isWhitespace).map(String.init) }

    /// Na ordem em que foram ditas. Uma comida repetida vale pela última vez: "dois ovos, não, três ovos".
    public static func all(in text: String) -> [SpokenFood] {
        let words = words(of: text)
        let slugs = words.map { $0.slug }
        var foods: [SpokenFood] = []
        var quantity: (text: String, start: Int)?
        var index = 0
        while index < words.count {
            if let number = SpokenNumber.value(slugs[index]) {
                quantity = (Format.number(number), index)
            } else if slugs[index].firstMatch(of: /^(\d+)(g|ml|kg|l)$/) != nil {
                quantity = (slugs[index], index)
            } else if let food = FoodEmoji.longest(slugs, at: index) {
                let before = index > 0 ? slugs[index - 1] : ""
                let isDetail = before == "sem" || before == "de" && index > 1 && foods.last?.words.upperBound == index - 1
                if !isDetail {
                    let start = quantity?.start ?? index
                    let name = words[index..<index + food.length].joined(separator: " ").trimmingCharacters(in: .punctuationCharacters).lowercased()
                    let measure = start < index ? words[(start + 1)..<index].joined(separator: " ").lowercased() : ""
                    let label = [quantity?.text, measure, name].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
                    foods.removeAll { $0.key == food.key }
                    foods.append(SpokenFood(label: label.uppercasedFirst, emoji: food.emoji, words: start..<index + food.length, key: food.key))
                }
                (quantity, index) = (nil, index + food.length - 1)
            } else if quantity != nil, !measures.contains(slugs[index].singular) {
                quantity = nil
            }
            index += 1
        }
        return foods
    }

    /// O que cabe entre o número e a comida: "duas fatias de pão".
    private static let measures: Set<String> = [
        "de", "da", "do", "g", "ml", "grama", "fatia", "colher", "sopa", "cha", "xicara", "copo", "pedaco", "unidade", "lata", "pote", "prato", "taca",
        "concha", "file", "gomo", "barra", "pacote", "porcao", "garrafa", "punhado", "bola", "espiga", "ramo", "folha", "cacho", "tigela", "caneca",
    ]
}

enum SpokenNumber {
    private static let values: [String: Double] = [
        "um": 1, "uma": 1, "dois": 2, "duas": 2, "tres": 3, "quatro": 4, "cinco": 5, "seis": 6, "sete": 7, "oito": 8, "nove": 9, "dez": 10,
        "onze": 11, "doze": 12, "treze": 13, "quatorze": 14, "catorze": 14, "quinze": 15, "dezesseis": 16, "dezessete": 17, "dezoito": 18,
        "dezenove": 19, "vinte": 20, "trinta": 30, "quarenta": 40, "cinquenta": 50, "cem": 100, "duzentos": 200, "duzentas": 200, "meio": 0.5, "meia": 0.5,
    ]

    static func value(_ slug: String) -> Double? { values[slug] ?? Double(slug).flatMap { $0 > 0 ? $0 : nil } }

    /// De 2 a 10, por extenso.
    static func text(_ value: Int, isFeminine: Bool) -> String? {
        let words = ["dois", "três", "quatro", "cinco", "seis", "sete", "oito", "nove", "dez"]
        guard (2...10).contains(value) else { return nil }
        return value == 2 && isFeminine ? "duas" : words[value - 2]
    }
}

/// O desenho de cada comida, pelo nome. Aparece no prato que não tem foto.
public enum FoodEmoji {
    /// A do alimento ou `nil` se não houver uma parecida.
    public static func of(_ name: String) -> String? {
        let words = name.split(whereSeparator: \.isWhitespace).map { String($0).slug }
        return words.indices.lazy.compactMap { longest(words, at: $0)?.emoji }.first
    }

    /// A de um prato: com um alimento só, a dele, como na Conversa; com mais, a do nome. Assim o prato de Hoje e o da Conversa
    /// têm o mesmo desenho.
    public static func of(_ dish: MealOption) -> String? {
        dish.items.count == 1 ? of(dish.items[0].name) ?? of(dish.name) : of(dish.name)
    }

    /// Até três palavras: "pão de queijo" não é pão.
    static func longest(_ slugs: [String], at index: Int) -> (key: String, emoji: String, length: Int)? {
        for length in stride(from: min(3, slugs.count - index), through: 1, by: -1) {
            let key = slugs[index..<index + length].joined(separator: "-")
            // Na fala, o plural fica na primeira palavra ou em todas.
            for key in [key, slugs[index..<index + length].map(singular).joined(separator: "-")] {
                if let emoji = names[key] { return (key, emoji, length) }
            }
        }
        return nil
    }

    /// Sem acento, "pães" chega como "paes".
    private static func singular(_ slug: String) -> String {
        for (end, one) in [("oes", "ao"), ("aes", "ao"), ("eis", "el"), ("ais", "al"), ("ns", "m"), ("res", "r"), ("zes", "z")] where slug.hasSuffix(end) {
            return slug.dropLast(end.count) + one
        }
        return slug.hasSuffix("s") && slug.count > 3 ? String(slug.dropLast()) : slug
    }

    private static let names: [String: String] = {
        let groups: [(String, String)] = [
            ("🥚", "ovo clara gema"), ("🍳", "omelete ovo-frito ovo-mexido"), ("🥖", "pao pao-frances baguete"), ("🍞", "pao-de-forma pao-integral torrada"),
            ("🧀", "queijo mucarela ricota requeijao cottage"), ("🫓", "tapioca cuscuz pao-sirio beiju crepioca"), ("🥞", "panqueca"), ("🧇", "waffle"),
            ("☕️", "cafe cappuccino cafezinho"), ("🍵", "cha mate chimarrao"), ("🥛", "leite iogurte whey vitamina kefir coalhada"),
            ("🧃", "suco"), ("🥤", "refrigerante refri coca guarana shake smoothie"), ("🍺", "cerveja chope"), ("🍷", "vinho"), ("🥥", "coco agua-de-coco"),
            ("🍚", "arroz"), ("🫘", "feijao lentilha grao-de-bico feijoada"), ("🍝", "macarrao massa lasanha espaguete nhoque"), ("🍗", "frango peito-de-frango sobrecoxa coxa"),
            ("🥩", "carne bife picanha alcatra patinho churrasco fraldinha"), ("🥓", "bacon"), ("🌭", "linguica salsicha cachorro-quente"), ("🍖", "porco costela lombo bisteca"),
            ("🐟", "peixe atum tilapia sardinha salmao bacalhau"), ("🦐", "camarao"), ("🍣", "sushi sashimi temaki"), ("🥗", "salada alface rucula couve espinafre"),
            ("🥦", "brocolis"), ("🍅", "tomate"), ("🥕", "cenoura"), ("🥒", "pepino abobrinha"), ("🌽", "milho polenta pamonha"), ("🥔", "batata pure mandioca aipim macaxeira"),
            ("🍠", "batata-doce"), ("🍟", "batata-frita"), ("🍆", "berinjela"), ("🎃", "abobora"), ("🍄", "cogumelo"), ("🍲", "sopa caldo ensopado"), ("🍜", "lamen"),
            ("🍌", "banana"), ("🍎", "maca"), ("🍐", "pera"), ("🍊", "laranja tangerina mexerica bergamota"), ("🍋", "limao"), ("🍇", "uva"), ("🍓", "morango"),
            ("🍉", "melancia"), ("🍈", "melao"), ("🍍", "abacaxi"), ("🥭", "manga mamao"), ("🥑", "abacate guacamole"), ("🥝", "kiwi"), ("🍒", "cereja acerola"),
            ("🫐", "mirtilo acai"), ("🍑", "pessego goiaba"), ("🥜", "amendoim castanha amendoa noz pasta-de-amendoim pacoca"), ("🥣", "aveia granola mingau cereal"),
            ("🍫", "chocolate brigadeiro bombom"), ("🍪", "biscoito bolacha cookie"), ("🍰", "bolo torta"), ("🍦", "sorvete picole"), ("🍮", "pudim danette mousse"), ("🍩", "rosquinha donut sonho"),
            ("🍯", "mel"), ("🧈", "manteiga margarina"), ("🍕", "pizza"), ("🍔", "hamburguer"), ("🥪", "sanduiche lanche misto misto-quente"), ("🌮", "taco burrito"),
            ("🥟", "pastel coxinha esfiha empada quibe kibe empadinha salgado bolinho risole"), ("🥐", "croissant"), ("🧆", "pao-de-queijo falafel"), ("🍿", "pipoca"), ("🫒", "azeitona azeite"),
        ]
        return Dictionary(groups.flatMap { emoji, names in names.split(separator: " ").map { (String($0), emoji) } }) { first, _ in first }
    }()
}
