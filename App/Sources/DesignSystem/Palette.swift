import SwiftUI

/// A paleta inteira: um verde, neutros e dois azuis só para a água. Quem dá cor ao app é a comida.
extension ShapeStyle where Self == Color {
    static var leaf: Color { Color(hex: 0x1E6B43) }
    static var ink: Color { Color(hex: 0x17231B) }
    static var muted: Color { Color(hex: 0x5A665D) }
    /// No catálogo de assets porque a tela de abertura também usa.
    static var ground: Color { Color("Ground") }
    static var soft: Color { Color(hex: 0xE7EAE2) }
    static var line: Color { Color(hex: 0xDCE0D6) }
    static var water: Color { Color(hex: 0xB5DCF3) }
    /// O botão da água.
    static var deepWater: Color { Color(hex: 0x14587F) }

    // As da comida, só no prato vivo que aparece enquanto o ChatGPT responde.
    static var tomato: Color { Color(hex: 0xE8623D) }
    static var saffron: Color { Color(hex: 0xF4B04A) }
    static var avocado: Color { Color(hex: 0xA5C66B) }
    static var beet: Color { Color(hex: 0xB5446E) }
    static var cream: Color { Color(hex: 0xFFF0D2) }

    // Os macros, sempre nas mesmas cores: proteína, carboidrato, gordura.
    static var protein: Color { Color(hex: 0xA3375F) }
    static var carbs: Color { Color(hex: 0xB7791F) }
    static var fat: Color { Color(hex: 0x4E7A2A) }
    /// O fundo de Hoje e do Plano: creme no alto, verde bem claro embaixo.
    static var morning: Color { Color(hex: 0xF7F1DF) }
    static var meadow: Color { Color(hex: 0xE3EEDC) }
}

extension Color {
    fileprivate init(hex: UInt32) {
        self.init(
            red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}
