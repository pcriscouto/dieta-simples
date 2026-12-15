import SwiftUI

struct PillStyle: ButtonStyle {
    /// O preto é só do botão que leva ao ChatGPT.
    enum Kind { case filled, water, black, white, soft, plain }
    let kind: Kind
    let height: CGFloat
    let fullWidth: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .lineLimit(1)
            .padding(.horizontal, fullWidth ? 6 : 18)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: height)
            .foregroundStyle([.filled, .water, .black].contains(kind) ? .white : .ink)
            .background(background, in: .capsule)
            .contentShape(.capsule)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }

    private var background: Color {
        switch kind {
        case .filled: .leaf
        case .water: .deepWater
        case .black: .black
        case .white: .white
        case .soft: .soft
        case .plain: .clear
        }
    }
}

extension ButtonStyle where Self == PillStyle {
    static func pill(_ kind: PillStyle.Kind, height: CGFloat = 54, fullWidth: Bool = true) -> PillStyle {
        PillStyle(kind: kind, height: height, fullWidth: fullWidth)
    }
}
