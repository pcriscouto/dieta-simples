import SwiftUI

extension View {
    /// A letra dos títulos e números.
    func display(_ style: Font.TextStyle) -> some View {
        font(.system(style, design: .rounded, weight: .semibold))
    }
}

struct Hairline: View {
    var body: some View { Color.line.frame(height: 1) }
}

/// O círculo de marcar, igual em refeições e vitaminas.
struct CheckMark: View {
    let isOn: Bool

    var body: some View {
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 27, weight: isOn ? .semibold : .light))
            .foregroundStyle(isOn ? Color.leaf : .muted)
            .contentTransition(.symbolEffect(.replace))
    }
}

/// O título de uma tela, com a ação dela à direita.
struct ScreenHeader<Action: View>: View {
    let title: String
    @ViewBuilder let action: Action

    var body: some View {
        HStack {
            Text(title).display(.largeTitle).accessibilityAddTraits(.isHeader)
            Spacer()
            action
        }
    }
}

/// Uma linha grande para escolher uma entre poucas opções.
struct ChoiceRow: View {
    let title: String
    let detail: String
    var symbol: String?
    let isOn: Bool
    var background = Color.white
    let pick: () -> Void

    var body: some View {
        Button(action: pick) {
            HStack(spacing: 16) {
                if let symbol { Image(systemName: symbol).font(.title3).frame(width: 30) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).display(.headline)
                    Text(detail).font(.subheadline)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .foregroundStyle(isOn ? .white : .ink)
            .background(isOn ? Color.leaf : background, in: .rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// O conteúdo de uma folha que sobe de baixo, com a altura do próprio conteúdo.
struct FittedSheet<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var height = 360.0

    var body: some View {
        ScrollView {
            content
                .padding(20)
                .padding(.top, 10)
                .onGeometryChange(for: Double.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height)])
        .presentationBackground(.white)
        .foregroundStyle(.ink)
    }
}
