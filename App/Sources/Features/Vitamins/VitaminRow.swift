import DietDomain
import SwiftUI

struct VitaminRow: View {
    let entry: DayOverview.VitaminEntry
    /// Tomada ou não em cada dia, de segunda a domingo.
    let week: [Bool]
    let onToggle: () -> Void
    let onRemove: () -> Void

    var body: some View {
        Button { withAnimation(.snappy, onToggle) } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(entry.vitamin.name).font(.body.weight(.semibold))
                    Text(entry.vitamin.dose).font(.subheadline).foregroundStyle(.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                HStack(spacing: 4.5) {
                    ForEach(Array(week.enumerated()), id: \.offset) { _, isTaken in
                        Circle()
                            .fill(isTaken ? Color.leaf : .clear)
                            .strokeBorder(isTaken ? Color.leaf : .muted.opacity(0.6), lineWidth: 1.2)
                            .frame(width: 8, height: 8)
                    }
                }
                CheckMark(isOn: entry.isTaken)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .background(.white, in: .rect(cornerRadius: 22))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(entry.vitamin.name), \(entry.vitamin.dose)")
        .accessibilityValue(entry.isTaken ? "Tomada" : "Não tomada")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, onToggle)
        .accessibilityAction(named: "Excluir", onRemove)
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 22))
        .contextMenu {
            Button("Excluir", systemImage: "trash", role: .destructive, action: onRemove)
        }
    }
}
