import SwiftUI

/// Um texto do cabeçalho que vira como folhinha de calendário quando o dia muda: para um dia anterior, a folha nova cai de
/// cima; para um mais recente, sobe de baixo.
struct DayFlip<Label: View>: View {
    /// "2026-12-16": a ordem das chaves é a ordem dos dias.
    let day: String
    /// A segunda folha vira um instante depois da primeira.
    var delay = 0.0
    @ViewBuilder let label: () -> Label
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// O dia de antes da troca: comparado com o novo no mesmo instante em que as folhas trocam, diz a direção.
    @State private var last: String?

    var body: some View {
        ZStack(alignment: .leading) {
            label()
                .id(day)
                .transition(transition)
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.25).delay(delay), value: day)
        .onAppear { last = day }
        .onChange(of: day) { _, new in last = new }
    }

    private var isBack: Bool { last.map { day < $0 } ?? true }

    private var transition: AnyTransition {
        if reduceMotion { return .opacity }
        // A folha gira pela borda de cima ou de baixo: a nova chega do lado de onde o tempo veio.
        let incoming = AnyTransition.modifier(
            active: Leaf(angle: isBack ? 90 : -90, anchor: isBack ? .top : .bottom),
            identity: Leaf(angle: 0, anchor: isBack ? .top : .bottom))
        let outgoing = AnyTransition.modifier(
            active: Leaf(angle: isBack ? -90 : 90, anchor: isBack ? .bottom : .top),
            identity: Leaf(angle: 0, anchor: isBack ? .bottom : .top))
        return .asymmetric(insertion: incoming, removal: outgoing)
    }
}

/// Uma folha girada em torno de uma das bordas; de lado, ela some.
private struct Leaf: ViewModifier {
    let angle: Double
    let anchor: UnitPoint

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(angle), axis: (x: 1, y: 0, z: 0), anchor: anchor, perspective: 0.5)
            .opacity(1 - min(abs(angle) / 90, 1))
    }
}
