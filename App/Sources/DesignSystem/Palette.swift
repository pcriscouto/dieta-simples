import SwiftUI

/// A paleta sai da logo: um prato creme com a borda de terracota, uma folha verde-musgo, um sol de açafrão e uma fatia cor de
/// ferrugem, recortados à mão. Tudo é quente, como papel e barro; o azul é só da água. Quem dá cor ao app é a comida.
extension ShapeStyle where Self == Color {
    /// O verde da folha, um tom mais fundo para o branco ler bem em cima dele.
    static var leaf: Color { Color(hex: 0x2E6A4A) }
    /// O verde da folha como está na logo: o alto dos botões verdes.
    static var moss: Color { Color(hex: 0x3F7D58) }
    /// O preto quente do nome na logo.
    static var ink: Color { Color(hex: 0x1F1E1B) }
    static var muted: Color { Color(hex: 0x655E54) }
    /// No catálogo de assets porque a tela de abertura também usa.
    static var ground: Color { Color("Ground") }
    /// O creme do prato da logo, para os cartões: um branco que não é frio.
    static var card: Color { Color(hex: 0xFFFDF8) }
    static var soft: Color { Color(hex: 0xEFE8DA) }
    static var line: Color { Color(hex: 0xE5DCCB) }
    static var water: Color { Color(hex: 0xC5E0EE) }
    /// O botão da água.
    static var deepWater: Color { Color(hex: 0x2B5F7E) }

    /// A borda do prato da logo. Em fundo, com texto grande ou num traço; para texto pequeno, `terracotta`.
    static var clay: Color { Color(hex: 0xCC6F4A) }
    /// A mesma terracota, funda o bastante para texto branco em cima e para letra pequena.
    static var terracotta: Color { Color(hex: 0xB85C38) }

    // As da comida, só no prato vivo que aparece enquanto o ChatGPT responde, e em detalhes.
    static var tomato: Color { Color(hex: 0xCC6F4A) }
    static var saffron: Color { Color(hex: 0xE5A136) }
    static var avocado: Color { Color(hex: 0x8FAE5E) }
    /// As vitaminas: uma ameixa que conversa com o barro.
    static var beet: Color { Color(hex: 0x8A4566) }
    static var cream: Color { Color(hex: 0xF8F2E6) }

    // Os macros, sempre nas mesmas cores e todos com leitura em fundo claro: proteína, carboidrato, gordura.
    static var protein: Color { Color(hex: 0x9E3D2A) }
    static var carbs: Color { Color(hex: 0x9C6810) }
    static var fat: Color { Color(hex: 0x566F28) }
    /// O fundo de Hoje e do Plano: papel creme no alto, com um sopro de sálvia embaixo.
    static var morning: Color { Color(hex: 0xFAF5EB) }
    static var meadow: Color { Color(hex: 0xEDEDE0) }
}

extension Color {
    fileprivate init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
