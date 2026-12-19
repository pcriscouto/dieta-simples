import SwiftUI

/// Os botões em cápsula. Os cheios têm um pouco de volume, como a folha da logo: mais claros no alto, um fio de luz na borda e
/// uma sombra da própria cor. Os suaves são de papel, com um traço fino em volta. Ao apertar, afundam um pouco.
struct PillStyle: ButtonStyle {
    /// O preto é só do botão que leva ao ChatGPT.
    enum Kind { case filled, water, black, white, soft, plain }
    let kind: Kind
    let height: CGFloat
    let fullWidth: Bool
    var inset: CGFloat = 18

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .lineLimit(1)
            .padding(.horizontal, fullWidth ? 6 : inset)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: height)
            .foregroundStyle(isSolid ? .white : .ink)
            .background { surface(pressed: pressed) }
            .contentShape(.capsule)
            .scaleEffect(pressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.18), value: pressed)
    }

    private var isSolid: Bool { [.filled, .water, .black].contains(kind) }

    @ViewBuilder private func surface(pressed: Bool) -> some View {
        switch kind {
        case .filled: solid(top: .moss, bottom: .leaf, pressed: pressed)
        case .water: solid(top: Color(red: 0.24, green: 0.45, blue: 0.58), bottom: .deepWater, pressed: pressed)
        case .black: solid(top: Color(red: 0.2, green: 0.19, blue: 0.17), bottom: .ink, pressed: pressed)
        case .white:
            Capsule().fill(Color.card)
                .overlay { Capsule().strokeBorder(Color.line, lineWidth: 1) }
                .shadow(color: .ink.opacity(pressed ? 0.04 : 0.08), radius: pressed ? 3 : 8, y: pressed ? 1 : 3)
        case .soft:
            Capsule().fill(pressed ? Color.line : Color.soft)
                .overlay { Capsule().strokeBorder(Color.ink.opacity(0.06), lineWidth: 1) }
        case .plain: Color.clear
        }
    }

    private func solid(top: Color, bottom: Color, pressed: Bool) -> some View {
        Capsule()
            .fill(LinearGradient(colors: pressed ? [bottom, bottom] : [top, bottom], startPoint: .top, endPoint: .bottom))
            // O fio de luz no alto da borda.
            .overlay {
                Capsule().strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0)], startPoint: .top, endPoint: .center), lineWidth: 1)
            }
            .shadow(color: bottom.opacity(pressed ? 0.15 : 0.3), radius: pressed ? 4 : 10, y: pressed ? 2 : 5)
    }
}

extension ButtonStyle where Self == PillStyle {
    static func pill(_ kind: PillStyle.Kind, height: CGFloat = 54, fullWidth: Bool = true, inset: CGFloat = 18) -> PillStyle {
        PillStyle(kind: kind, height: height, fullWidth: fullWidth, inset: inset)
    }
}
