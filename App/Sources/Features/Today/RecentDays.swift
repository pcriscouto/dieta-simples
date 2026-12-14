import DietApplication
import DietDomain
import SwiftUI

/// Os últimos sete dias, cada um com o quanto foi cumprido. Tocar num dia abre ele na tela Hoje, para corrigir.
struct RecentDays: View {
    @Environment(AppModel.self) private var model
    let selection: CalendarDay
    let onPick: (CalendarDay) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(model.recent, content: cell)
        }
    }

    private func cell(_ day: CalendarDay) -> some View {
        let isOn = day == selection
        let progress = model.diary.overview(of: day)?.progress ?? 0
        return Button { withAnimation(.snappy) { onPick(day) } } label: {
            VStack(spacing: 4) {
                Text(day == model.today ? "Hoje" : day.weekday.shortName)
                    .font(.caption.weight(isOn ? .bold : .medium))
                    .foregroundStyle(isOn ? .ink : .muted)
                ProgressCircle(progress: progress, number: day.number, isOn: isOn).frame(width: 38, height: 38)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(day == model.today ? "Hoje" : day.weekday.name), dia \(day.number)")
        .accessibilityValue("\(Int(progress * 100))% cumprido")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct ProgressCircle: View {
    let progress: Double
    let number: Int
    let isOn: Bool

    private var isFull: Bool { progress == 1 }
    /// Quase completo precisa parecer incompleto: sobra sempre uma abertura visível.
    private var drawn: Double { isFull ? 1 : min(progress, 0.88) }

    var body: some View {
        ZStack {
            Circle().fill(isFull ? Color.leaf : isOn ? .white : .clear)
            Circle().strokeBorder(Color.line, lineWidth: 3.5)
            Circle().inset(by: 1.75)
                .trim(from: 0, to: drawn)
                .stroke(Color.leaf, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(progress > 0 ? 1 : 0)
            if isFull {
                Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
            } else {
                Text("\(number)")
                    .font(.system(size: 15, weight: isOn ? .bold : .medium, design: .rounded))
                    .foregroundStyle(isOn ? .ink : .muted)
            }
        }
        .animation(.spring(duration: 0.6), value: progress)
    }
}
