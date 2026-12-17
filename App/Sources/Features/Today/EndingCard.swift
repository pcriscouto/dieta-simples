import DietApplication
import DietDomain
import SwiftUI

/// No lugar da refeição quando não falta nenhuma. Verde só com o dia fechado de verdade: refeições, vitaminas e água.
struct EndingCard: View {
    @Environment(PhotoLibrary.self) private var photos
    let ending: TodayState.Ending
    let day: DayOverview
    let balance: DayBalance
    /// De qual refeição é cada dose de uma vitamina tomada mais de uma vez.
    let repeated: [DayOverview.VitaminEntry.ID: String]
    let onVitamin: (DayOverview.VitaminEntry) -> Void
    let onAll: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            plates
            Text(ending.title).display(.largeTitle).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 5) {
                Text("Calorias · \(balance.difference(.calories))").display(.headline)
                Text(balance.insight).font(.subheadline)
            }
            .padding(.vertical, 4)
            BalanceButton(balance: balance)
            if let message = ending.message {
                Text(message).font(.subheadline).padding(.top, 4).foregroundStyle(day.isComplete ? Color.white.opacity(0.85) : .muted)
            }
            if !day.pendingVitamins.isEmpty {
                FlowLayout {
                    ForEach(day.pendingVitamins, content: chip)
                }
                .padding(.top, 10)
                if day.pendingVitamins.count > 1 {
                    Button("Tomei todas") { withAnimation(.snappy, onAll) }
                        .font(.headline)
                        .buttonStyle(.pill(.filled, height: 50))
                        .padding(.top, 8)
                }
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        .foregroundStyle(day.isComplete ? .white : .ink)
        .background(day.isComplete ? Color.leaf : .white)
        .clipShape(.rect(cornerRadius: 32))
    }

    /// Três pratos do dia, saindo pelas bordas. Sem nenhuma foto, só o texto.
    private var plates: some View {
        let dishes = day.meals.filter(\.isEaten).map(\.dish).filter { photos.image(of: $0) != nil }.suffix(3)
        return GeometryReader { proxy in
            let size = min(proxy.size.height * 0.8, 220)
            let places = [CGPoint(x: 0.08, y: 0.5), CGPoint(x: 0.56, y: 0.22), CGPoint(x: 0.94, y: 0.66)]
            // Num espaço baixo, com muitas vitaminas na lista, os pratos ficariam minúsculos.
            ForEach(Array(zip(size < 80 ? [] : dishes, places).enumerated()), id: \.offset) { index, item in
                Plate(dish: item.0)
                    .frame(width: index == 1 ? size : size * 0.8)
                    .shadow(color: .ink.opacity(0.25), radius: 14, y: 8)
                    .position(x: proxy.size.width * item.1.x, y: proxy.size.height * item.1.y)
            }
        }
        .accessibilityHidden(true)
    }

    private func chip(_ entry: DayOverview.VitaminEntry) -> some View {
        Button { withAnimation(.snappy) { onVitamin(entry) } } label: {
            HStack(spacing: 8) {
                Image(systemName: "circle").font(.title3).foregroundStyle(.leaf)
                VStack(alignment: .leading, spacing: 0) {
                    Text(entry.vitamin.name).font(.subheadline.weight(.semibold))
                    if let meal = repeated[entry.id] { Text(meal).font(.caption) }
                }
            }
        }
        .buttonStyle(.pill(.soft, height: 48, fullWidth: false))
        .accessibilityLabel([entry.vitamin.name, repeated[entry.id]].compactMap(\.self).joined(separator: ", "))
    }
}
