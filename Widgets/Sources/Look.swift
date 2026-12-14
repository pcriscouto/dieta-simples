import DietGlance
import SwiftUI
import WidgetKit

/// As cores de um widget: claras de dia, escuras à noite e só com transparências quando é o iOS que pinta.
struct Look {
    enum Kind { case light, night, tinted }
    let kind: Kind

    /// O fundo só some no modo Em Espera, que é preto.
    init(_ light: Moment.Light, mode: WidgetRenderingMode, hasBackground: Bool) {
        kind = mode != .fullColor ? .tinted : light == .night || !hasBackground ? .night : .light
    }

    var background: Color { kind == .night ? .ink : .white }
    var text: Color { kind == .light ? .ink : .white }
    var accent: Color { pick(.leaf, .paleLeaf, .white) }
    var button: Color { pick(.leaf, .paleLeaf, .white.opacity(0.28)) }
    var onButton: Color { pick(.white, .ink, .white) }
    var water: Color { pick(.water, Color(red: 0.12, green: 0.37, blue: 0.53), .white.opacity(0.25)) }
    var waterButton: Color { pick(.deepWater, .water, .white.opacity(0.28)) }
    var onWaterButton: Color { pick(.white, .ink, .white) }
    /// Um prato vazio e a borda dele.
    var china: Color { pick(Color(white: 0.98), Color(red: 0.17, green: 0.23, blue: 0.19), .white.opacity(0.12)) }
    var rim: Color { pick(Color(red: 0.88, green: 0.9, blue: 0.86), Color(red: 0.24, green: 0.31, blue: 0.26), .white.opacity(0.3)) }
    var capsule: Color { pick(Color(red: 0.89, green: 0.91, blue: 0.87), Color(red: 0.2, green: 0.28, blue: 0.23), .white.opacity(0.2)) }

    private func pick(_ light: Color, _ night: Color, _ tinted: Color) -> Color {
        switch kind {
        case .light: light
        case .night: night
        case .tinted: tinted
        }
    }
}

extension ShapeStyle where Self == Color {
    /// O verde da paleta, claro para fundos escuros.
    fileprivate static var paleLeaf: Color { Color(red: 0.66, green: 0.87, blue: 0.74) }
}

extension EnvironmentValues {
    @Entry var look = Look(.day, mode: .fullColor, hasBackground: true)
}

/// Mede o widget, escolhe as cores e pinta o fundo.
struct Canvas<Content: View>: View {
    @Environment(\.widgetRenderingMode) private var mode
    @Environment(\.showsWidgetContainerBackground) private var hasBackground
    let light: Moment.Light
    var background: ((Look) -> Color)?
    @ViewBuilder let content: (CGSize) -> Content

    var body: some View {
        let look = Look(light, mode: mode, hasBackground: hasBackground)
        GeometryReader { proxy in
            content(proxy.size).frame(width: proxy.size.width, height: proxy.size.height)
        }
        .foregroundStyle(look.text)
        .environment(\.look, look)
        // As cores vêm da hora, não do modo escuro do iPhone.
        .environment(\.colorScheme, look.kind == .light ? .light : .dark)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .containerBackground(background?(look) ?? look.background, for: .widget)
    }
}

extension View {
    /// Títulos e números, como no app.
    func rounded(_ size: CGFloat) -> some View { font(.system(size: size, weight: .bold, design: .rounded)) }
}

/// Um botão de widget: cor cheia e, com letras maiores, espaço para crescer.
struct RoundButton: ButtonStyle {
    let color: Color
    let onColor: Color
    var height: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .rounded(16)
            .lineLimit(1)
            .padding(.horizontal, 18)
            .frame(height: height)
            .foregroundStyle(onColor)
            .background(color, in: .capsule)
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
