import SwiftUI

extension View {
    /// A letra dos títulos e números.
    func display(_ style: Font.TextStyle) -> some View {
        font(.system(style, design: .rounded, weight: .semibold))
    }

    /// O nome do prato e os títulos que pedem calor: serifa em itálico, na cor da folha.
    func dish(_ style: Font.TextStyle) -> some View {
        font(.system(style, design: .serif, weight: .regular).italic()).foregroundStyle(.leaf)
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
    var isOn = false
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

/// Ao lado de um título que pode ser reescrito.
struct PencilMark: View {
    var body: some View {
        Image(systemName: "pencil").font(.body.weight(.semibold)).foregroundStyle(.leaf).accessibilityHidden(true)
    }
}

struct LabeledField: View {
    let title: String
    let prompt: String
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.weight(.semibold)).accessibilityHidden(true)
            TextField(title, text: $text, prompt: Text(prompt))
                .accessibilityLabel(title)
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
                .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.muted.opacity(0.7), lineWidth: 1.5) }
        }
    }
}

/// O conteúdo de uma folha que sobe de baixo, com a altura do próprio conteúdo.
struct FittedSheet<Content: View>: View {
    var background = Color.white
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
        .presentationBackground(background)
        .foregroundStyle(.ink)
    }
}

extension Color {
    /// A sombra quente dos cartões: marrom de barro, nunca cinza.
    static var shade: Color { Color(red: 0.36, green: 0.26, blue: 0.16) }
}

extension View {
    /// O cartão de louça de Hoje e do Plano: creme, um traço fino na borda e uma sombra quente e baixa.
    func paperCard(cornerRadius: CGFloat, lift: CGFloat = 1) -> some View {
        background(Color.card, in: .rect(cornerRadius: cornerRadius))
            .overlay { RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(Color.line.opacity(0.8), lineWidth: 0.75) }
            .shadow(color: .shade.opacity(0.07 * lift), radius: 18 * lift, y: 8 * lift)
    }

    /// Os botões redondos dos títulos: creme, com o mesmo traço dos cartões.
    func paperCircle() -> some View {
        background(Color.card, in: .circle)
            .overlay { Circle().strokeBorder(Color.line.opacity(0.8), lineWidth: 0.75) }
            .shadow(color: .shade.opacity(0.06), radius: 6, y: 2)
    }
}
