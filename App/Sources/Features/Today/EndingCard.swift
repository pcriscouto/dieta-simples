import DietApplication
import DietDomain
import SwiftUI

/// No lugar da refeição quando não falta nenhuma. Verde só com o dia fechado de verdade: refeições, vitaminas e água.
/// Quando o dia fecha na frente da pessoa, os pratos chegam da faixa e o verde se espalha a partir do último.
struct EndingCard: View {
    @Environment(PhotoLibrary.self) private var photos
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let ending: TodayState.Ending
    let day: DayOverview
    let balance: DayBalance
    /// De qual refeição é cada dose de uma vitamina tomada mais de uma vez.
    let repeated: [DayOverview.VitaminEntry.ID: String]
    var places: PlatePlaces?
    /// Os pratos que ainda estão voando da faixa até aqui: o lugar deles espera vazio.
    var arriving: Set<DayOverview.MealEntry.ID> = []
    /// O verde espera os pratos chegarem.
    var holdsGreen = false
    let onVitamin: (DayOverview.VitaminEntry) -> Void
    let onAll: () -> Void

    /// De 0 a 1, o verde cobrindo o cartão. `nil` fora da passagem.
    @State private var reveal: Double?
    /// De onde o verde nasce: o prato do meio.
    @State private var origin: CGPoint?

    private nonisolated static let space = "fim"

    /// O cartão verde à vista, inteiro ou em parte.
    private var isGreen: Bool { day.isComplete && !holdsGreen }

    var body: some View {
        ZStack {
            if let reveal {
                // Durante a passagem, as duas versões uma sobre a outra; a verde aparece dentro de um círculo que cresce.
                content(isGreen: false).allowsHitTesting(false).accessibilityHidden(true)
                content(isGreen: true).mask { spreading(reveal) }
            } else {
                content(isGreen: isGreen)
            }
        }
        .coordinateSpace(.named(Self.space))
        .clipShape(.rect(cornerRadius: 32))
        .onChange(of: isGreen) { wasGreen, isGreen in
            guard isGreen, !wasGreen, !reduceMotion else { return }
            spread()
        }
        .sensoryFeedback(trigger: isGreen) { old, new in new && !old ? .success : nil }
    }

    private func content(isGreen: Bool) -> some View {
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
                Text(message).font(.subheadline).padding(.top, 4).foregroundStyle(isGreen ? Color.white.opacity(0.85) : .muted)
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
        .foregroundStyle(isGreen ? .white : .ink)
        .background(isGreen ? Color.leaf : .white)
    }

    /// Um círculo que nasce no prato do meio e cresce até cobrir o cartão.
    private func spreading(_ reveal: Double) -> some View {
        GeometryReader { proxy in
            let center = origin ?? CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 3)
            let reach = 2 * hypot(max(center.x, proxy.size.width - center.x), max(center.y, proxy.size.height - center.y))
            Circle()
                .frame(width: reach, height: reach)
                .scaleEffect(reveal)
                .position(center)
        }
    }

    private func spread() {
        reveal = 0
        withAnimation(.easeInOut(duration: 0.6)) { reveal = 1 } completion: { reveal = nil }
    }

    /// Três pratos do dia, saindo pelas bordas. Sem nenhuma foto, só o texto.
    private var plates: some View {
        let entries = day.meals.filter(\.isEaten).filter { photos.image(of: $0.dish) != nil }.suffix(3)
        return GeometryReader { proxy in
            let size = min(proxy.size.height * 0.8, 220)
            let spots = [CGPoint(x: 0.08, y: 0.5), CGPoint(x: 0.56, y: 0.22), CGPoint(x: 0.94, y: 0.66)]
            // Num espaço baixo, com muitas vitaminas na lista, os pratos ficariam minúsculos.
            ForEach(Array(zip(size < 80 ? [] : Array(entries), spots).enumerated()), id: \.offset) { index, item in
                let (entry, spot) = item
                Plate(dish: entry.dish)
                    .frame(width: index == 1 ? size : size * 0.8)
                    .shadow(color: .ink.opacity(0.25), radius: 14, y: 8)
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(PlatePlaces.space)) } action: { places?.inEnding[entry.id] = $0 }
                    .onGeometryChange(for: CGPoint.self) { proxy in
                        let frame = proxy.frame(in: .named(Self.space))
                        return CGPoint(x: frame.midX, y: frame.midY)
                    } action: { if index == 1 { origin = $0 } }
                    .opacity(arriving.contains(entry.id) ? 0 : 1)
                    .position(x: proxy.size.width * spot.x, y: proxy.size.height * spot.y)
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
