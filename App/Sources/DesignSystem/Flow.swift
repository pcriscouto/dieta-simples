import SwiftUI

extension Animation {
    /// O movimento da Conversa: tudo o que muda junto usa a mesma mola, para parecer uma coisa só.
    static let flow = Animation.spring(duration: 0.55, bounce: 0.14)
}

/// Surge do desfoque, como quem chega de longe, e some do mesmo jeito.
struct Mist: Transition {
    var rise: CGFloat = 14
    var scale: CGFloat = 0.97

    func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .opacity(phase.isIdentity ? 1 : 0)
            .blur(radius: phase.isIdentity ? 0 : 8)
            .scaleEffect(phase.isIdentity ? 1 : scale)
            .offset(y: phase == .willAppear ? rise : 0)
    }
}

extension Transition where Self == Mist {
    static var mist: Mist { Mist() }
}

/// O prato da abertura e o prato vivo são o mesmo: ao enviar, um vira o outro.
struct Morph: ViewModifier {
    let link: Namespace.ID?

    func body(content: Content) -> some View {
        if let link { content.matchedGeometryEffect(id: "prato", in: link) } else { content }
    }
}

/// O texto que chega aos poucos: cada letra nova se firma a partir do desfoque, em vez de aparecer de repente.
struct ArrivingText: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let text: Text
    /// Quantas letras já chegaram.
    let count: Int
    @State private var shown: Double

    /// - Parameter from: as letras que já estavam na tela e não precisam chegar de novo.
    init(_ text: Text, count: Int, from: Int = 0) {
        (self.text, self.count) = (text, count)
        _shown = State(initialValue: from > 0 ? Double(from) + ArrivingLetters.softness : 0)
    }

    var body: some View {
        if reduceMotion {
            text
        } else {
            text
                .contentTransition(.identity)
                .textRenderer(ArrivingLetters(shown: shown))
                .onChange(of: count, initial: true) { _, count in
                    // Uma correção mais curta só encurta: nada do que já se lê volta a se apagar.
                    let end = Double(count) + ArrivingLetters.softness
                    if end < shown { shown = end } else { withAnimation(.smooth(duration: 0.5)) { shown = end } }
                }
        }
    }
}

private struct ArrivingLetters: TextRenderer {
    /// A largura da onda, em letras.
    static let softness = 9.0
    var shown: Double

    var animatableData: Double {
        get { shown }
        set { shown = newValue }
    }

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        var index = 0.0
        for line in layout {
            let letters = line.reduce(0) { $0 + $1.count }
            // As linhas prontas são desenhadas inteiras: é quase tudo, quase sempre.
            if index + Double(letters) + Self.softness <= shown {
                context.draw(line)
                index += Double(letters)
                continue
            }
            for run in line {
                for letter in run {
                    let clear = min(max((shown - index) / Self.softness, 0), 1)
                    index += 1
                    guard clear > 0 else { continue }
                    var copy = context
                    copy.opacity = clear
                    if clear < 1 {
                        copy.addFilter(.blur(radius: (1 - clear) * 5))
                        copy.translateBy(x: 0, y: (1 - clear) * 5)
                    }
                    copy.draw(letter)
                }
            }
        }
    }
}
