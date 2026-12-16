import DietDomain
import SwiftUI

struct VitaminRow: View {
    let entry: DayOverview.VitaminEntry
    /// Tomada ou não em cada dia, de segunda a domingo.
    let week: [Bool]
    /// A posição de hoje em `week`.
    let today: Int
    /// Em vez de marcar, o toque exclui.
    let isEditing: Bool
    let onToggle: () -> Void
    let onRemove: () -> Void

    var body: some View {
        Button { if isEditing { onRemove() } else { withAnimation(.snappy, onToggle) } } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.vitamin.name).font(.body.weight(.semibold))
                    Text(entry.vitamin.dose).font(.subheadline).foregroundStyle(.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if isEditing {
                    Image(systemName: "trash").font(.title3).foregroundStyle(.red).frame(height: 27)
                } else {
                    HStack(spacing: 4.5) { ForEach(Array(week.enumerated()), id: \.offset) { dot($0, isTaken: $1) } }
                    CheckMark(isOn: entry.isTaken)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .background(.white, in: .rect(cornerRadius: 22))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.vitamin.name), \(entry.vitamin.dose)")
        .accessibilityValue(
            isEditing
                ? "" : "\(entry.isTaken ? "Tomada" : "Não tomada"), \(week.count { $0 }.counted("dia", "dias")) nesta semana")
        .accessibilityHint(isEditing ? "Exclui a vitamina" : "")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, isEditing ? onRemove : onToggle)
        .accessibilityAction(named: "Excluir", onRemove)
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 22))
        .contextMenu {
            Button("Excluir", systemImage: "trash", role: .destructive, action: onRemove)
        }
    }

    /// Hoje é maior, e os dias que ainda não chegaram são só um ponto.
    private func dot(_ index: Int, isTaken: Bool) -> some View {
        let isToday = index == today
        let isFuture = index > today && !isTaken
        return Circle()
            .fill(isTaken ? Color.leaf : isFuture ? .line : .clear)
            .strokeBorder(isTaken || isToday ? Color.leaf : isFuture ? .clear : .muted.opacity(0.6), lineWidth: isToday ? 1.8 : 1.2)
            .frame(width: isToday ? 11 : isFuture ? 5 : 8)
            .frame(width: isToday ? 11 : 8, height: 11)
    }
}
