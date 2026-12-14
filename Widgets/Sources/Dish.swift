import DietGlance
import SwiftUI
import WidgetKit

/// Um prato: com comida, se a refeição está em aberto; vazio e com um sinal, depois de resolvida.
struct Dish: View {
    @Environment(\.look) private var look
    let meal: Glance.Meal
    let size: CGFloat
    /// O prato sai pelo canto do widget: o sinal fica na parte que aparece.
    var isCut = false

    var body: some View {
        let image = meal.state == .open ? meal.photo.flatMap { SharedPhotos.widgets.image($0, size: size) } : nil
        ZStack {
            China(size: size) {
                // No visual em vidro, o sinal apareceria por cima da foto.
                if image == nil {
                    Image(systemName: meal.state == .eaten ? "checkmark" : meal.state == .skipped ? "minus" : meal.symbol)
                        .font(.system(size: size * (isCut ? 0.24 : meal.state == .open ? 0.36 : 0.3), weight: .semibold))
                        .foregroundStyle(look.accent)
                        .offset(x: isCut ? -size * 0.08 : 0, y: isCut ? -size * 0.1 : 0)
                }
            }
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .widgetAccentedRenderingMode(.desaturated)
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(.circle)
                    .shadow(color: .black.opacity(look.kind == .light ? 0.18 : 0), radius: size * 0.05, y: size * 0.04)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel("\(meal.name), \(meal.dish)")
        .accessibilityValue(meal.state == .eaten ? "Comida" : meal.state == .skipped ? "Pulada" : "")
    }
}

/// Um prato vazio.
struct China<Content: View>: View {
    @Environment(\.look) private var look
    let size: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        Circle()
            .fill(look.china)
            .strokeBorder(look.rim, lineWidth: max(size * 0.04, 1.5))
            .overlay { content }
            .frame(width: size, height: size)
    }
}

/// "Almoço em 25 min" e o prato. Um nome comprido cede o lugar à hora.
struct MealText: View {
    @Environment(\.look) private var look
    let moment: Moment
    var size: CGFloat = 17
    var lines = 1
    var alignment = HorizontalAlignment.leading
    /// O espaço livre depois do nome do prato.
    var inset: CGFloat = 0

    var body: some View {
        VStack(alignment: alignment, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                Text(moment.title).fixedSize()
                Text(moment.shortTitle)
            }
            .lineLimit(1)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(look.accent)
            // Sem quebrar no hífen de "batata-doce".
            Text(moment.detail.replacing("-", with: "\u{2011}"))
                .rounded(size)
                .lineLimit(lines)
                .minimumScaleFactor(0.75)
                .multilineTextAlignment(alignment == .center ? .center : .leading)
                .contentTransition(.opacity)
                .padding(.trailing, inset)
        }
        .accessibilityElement(children: .combine)
    }
}

/// O botão principal: "Comi" e, logo depois do toque, "Desfazer".
struct EatButton: View {
    @Environment(\.look) private var look
    let moment: Moment

    var body: some View {
        if let meal = moment.meal {
            let isUndo = moment.isAnswered
            let action = isUndo ? WidgetAction.undo(meal: meal.id, day: moment.day.key) : .eat(meal: meal.id, day: moment.day.key)
            if !isUndo || meal.state == .eaten {
                Button(isUndo ? "Desfazer" : "Comi", intent: action.intent)
                    .buttonStyle(
                        RoundButton(color: isUndo ? look.capsule : look.button, onColor: isUndo ? look.text : look.onButton))
                    .accessibilityLabel(isUndo ? "Desfazer \(meal.name)" : "Comi, \(meal.dish)")
                    .fixedSize()
            }
        }
    }
}
