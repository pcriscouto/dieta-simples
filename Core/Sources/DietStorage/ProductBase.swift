import DietDomain
import Foundation

/// O Open Food Facts, uma base de produtos aberta e colaborativa. Só o código de barras sai do aparelho.
public struct ProductBase: Sendable {
    /// O conteúdo da resposta; lança um erro quando não houve resposta.
    public typealias Fetch = @Sendable (URL) async throws -> Data

    private let fetch: Fetch

    public init(fetch: @escaping Fetch = Self.download) { self.fetch = fetch }

    /// `nil` quando a base não conhece o produto. Lança um erro quando não deu para saber.
    public func product(_ code: Barcode) async throws -> Product? {
        var address = URLComponents(string: "https://world.openfoodfacts.org/api/v2/product/\(code.digits)")!
        address.queryItems = [
            URLQueryItem(
                name: "fields",
                value: "product_name,product_name_pt,brands,product_quantity_unit,nutrition_data_per,"
                    + "serving_quantity,serving_quantity_unit,nutriments")
        ]
        return try JSONDecoder().decode(Answer.self, from: try await fetch(address.url!)).product?.converted
    }

    public static let download: Fetch = { url in
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 10))
        // O 404 traz a mesma resposta de "não conheço".
        guard let status = (response as? HTTPURLResponse)?.statusCode, status == 200 || status == 404 else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}

private struct Answer: Decodable {
    struct Item: Decodable {
        var product_name: String?
        var product_name_pt: String?
        var brands: String?
        var product_quantity_unit: String?
        var nutrition_data_per: String?
        var serving_quantity: Number?
        var serving_quantity_unit: String?
        var nutriments: [String: Number]?

        /// Na porção do rótulo, quando ela tem a mesma unidade dos números, ou em 100 g.
        var converted: Product {
            let isLiquid = (product_quantity_unit ?? (nutrition_data_per == "100ml" ? "ml" : "g")) == "ml"
            let sameUnit = serving_quantity_unit == nil || serving_quantity_unit == (isLiquid ? "ml" : "g")
            let serving = serving_quantity?.value.flatMap { sameUnit && 1...1000 ~= $0 ? $0 : nil } ?? 100
            // Qualquer pessoa pode editar a base: o que é impossível em 100 g fica de fora.
            let number = { (key: String, limit: Double) in
                nutriments?[key]?.value.flatMap { 0...limit ~= $0 ? $0 * serving / 100 : nil }
            }
            return Product(
                name: name, amount: Amount(serving, isLiquid ? .milliliters : .grams),
                kcal: number("energy-kcal_100g", 900) ?? number("energy-kj_100g", 3766).map { $0 / 4.184 },
                proteinG: number("proteins_100g", 100), carbsG: number("carbohydrates_100g", 100), fatG: number("fat_100g", 100))
        }

        private var name: String {
            let clean = { (text: String?) in (text ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            let name = [product_name_pt, product_name].map(clean).first { !$0.isEmpty } ?? ""
            let brand = clean(brands?.split(separator: ",").first.map(String.init))
            return String((brand.isEmpty || name.slug.contains(brand.slug) ? name : "\(name) \(brand)").prefix(80))
                .trimmingCharacters(in: .whitespaces)
        }
    }

    /// A base mistura números, textos com números e textos vazios.
    struct Number: Decodable {
        var value: Double?

        init(from decoder: any Decoder) throws {
            let box = try decoder.singleValueContainer()
            value = (try? box.decode(Double.self)) ?? (try? box.decode(String.self)).flatMap(Double.init)
        }
    }

    var product: Item?
}
