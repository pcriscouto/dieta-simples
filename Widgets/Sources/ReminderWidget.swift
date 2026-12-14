import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct DietaSimplesWidgets: WidgetBundle {
    var body: some Widget { ReminderWidget() }
}

struct ReminderWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ReminderActivity.self) { context in
            LockScreenReminder(id: context.attributes.id, isMeal: !context.attributes.meal.isEmpty, content: context.state)
                .activityBackgroundTint(.white)
                .activitySystemActionForegroundColor(.leaf)
                .widgetURL(.today)
        } dynamicIsland: { context in
            let content = context.state
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { SmallPlate(content: content, size: 56, isDark: true) }
                DynamicIslandExpandedRegion(.center) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(content.name), \(content.time)").font(.subheadline).foregroundStyle(.white.opacity(0.7))
                        Text(content.title).font(.headline).fontDesign(.rounded).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Answers(id: context.attributes.id, isMeal: !context.attributes.meal.isEmpty, content: content, isDark: true)
                        .padding(.top, 6)
                }
            } compactLeading: {
                SmallPlate(content: content, size: 24, isDark: true)
            } compactTrailing: {
                Text(content.time).font(.system(.subheadline, design: .rounded, weight: .semibold)).monospacedDigit()
            } minimal: {
                SmallPlate(content: content, size: 24, isDark: true)
            }
            .widgetURL(.today)
        }
    }
}

extension URL {
    fileprivate static let today = URL(string: "dieta-simples://hoje")
}

private struct LockScreenReminder: View {
    let id: String
    let isMeal: Bool
    let content: ReminderActivity.ContentState

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 14) {
                SmallPlate(content: content, size: 68)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(content.name), \(content.time)").font(.subheadline.weight(.medium)).foregroundStyle(.leaf)
                    Text(content.title).font(.title3.weight(.semibold)).fontDesign(.rounded)
                        .lineLimit(content.detail.isEmpty ? 2 : 1)
                        .minimumScaleFactor(0.75)
                    if !content.detail.isEmpty {
                        HStack(spacing: 5) {
                            if content.hasVitamins { Image(systemName: "pills").font(.footnote) }
                            Text(content.detail).lineLimit(1)
                        }
                        .font(.subheadline)
                        .foregroundStyle(.muted)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            Answers(id: id, isMeal: isMeal, content: content)
        }
        .padding(14)
        .foregroundStyle(.ink)
        // O fundo é sempre claro, como no app.
        .environment(\.colorScheme, .light)
    }
}

/// Os botões ou, depois do toque, a resposta no lugar deles.
private struct Answers: View {
    let id: String
    let isMeal: Bool
    let content: ReminderActivity.ContentState
    var isDark = false

    var body: some View {
        if let answer = content.answer {
            Label(answer, systemImage: "checkmark")
                .font(.headline)
                .foregroundStyle(isDark ? Color.white : .leaf)
                .frame(maxWidth: .infinity, minHeight: 42)
        } else {
            HStack(spacing: 8) {
                if !isMeal {
                    button("Tomei", .everything, .filled)
                } else {
                    button(content.hasVitamins ? "Comi e tomei" : "Comi", .everything, .filled)
                    if content.hasVitamins { button("Só comi", .mealOnly, .soft).fixedSize() }
                    button("Pular", .skip, .soft).fixedSize()
                }
            }
            .font(.subheadline.weight(.semibold))
        }
    }

    private func button(_ title: String, _ answer: ReminderAnswer, _ kind: PillStyle.Kind) -> some View {
        Button(title, intent: AnswerReminder(answer, to: id))
            .buttonStyle(.pill(kind, height: 42, fullWidth: kind == .filled))
    }
}

/// A foto do prato ou, sem foto, o ícone da refeição.
private struct SmallPlate: View {
    let content: ReminderActivity.ContentState
    let size: CGFloat
    var isDark = false

    var body: some View {
        if let image {
            Image(uiImage: image).resizable().scaledToFill().frame(width: size, height: size).clipShape(.circle)
        } else {
            Image(systemName: content.symbol)
                .font(.system(size: size * 0.42, weight: .medium))
                .foregroundStyle(isDark ? Color.white : .leaf)
                .frame(width: size, height: size)
                .background(isDark ? Color.leaf : .soft, in: .circle)
        }
    }

    /// No tamanho em que aparece: o iOS troca por um espaço vazio uma imagem maior que o lugar dela.
    private var image: UIImage? {
        guard let name = content.photo, let folder = SharedPhotos.folder else { return nil }
        return UIImage(contentsOfFile: folder.appending(path: name).path)?
            .preparingThumbnail(of: CGSize(width: size * 3, height: size * 3))
    }
}
