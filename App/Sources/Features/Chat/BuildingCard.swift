import DietApplication
import DietDomain
import DietExchange
import SwiftUI

/// O cartão de uma resposta que ainda está chegando. Tem o mesmo desenho do cartão pronto: cada parte pousa no lugar dela.
struct BuildingCard: View {
    @Environment(PhotoLibrary.self) private var photos
    let progress: ChatProgress

    private var action: String {
        switch progress.kind {
        case .ate: "Comi"
        case .options: "Adicionar às opções"
        case .changes: "Usar no cardápio"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(progress.pieces.enumerated()), id: \.offset) { index, piece in
                if index > 0 { Hairline() }
                row(piece, isLast: index == progress.pieces.count - 1).transition(.opacity)
            }
        }
        .padding(16)
        .background(.white, in: .rect(cornerRadius: 22))
        .animation(.spring(duration: 0.45, bounce: 0.2), value: progress)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Montando o cartão")
    }

    private func row(_ piece: ChatProgress.Piece, isLast: Bool) -> some View {
        let dish = MealOption(name: piece.name ?? "", items: piece.foods)
        let hasPhoto = piece.name != nil && photos.image(of: dish) != nil
        return VStack(alignment: .leading, spacing: 12) {
            if progress.kind == .ate {
                HStack {
                    Text(piece.minutes.map(Format.time) ?? "Agora").font(.callout.weight(.semibold)).foregroundStyle(.leaf)
                    Spacer()
                    if !hasPhoto, FoodRow.fits(dish) { kcal(dish).display(.headline) }
                }
                .frame(minHeight: 36)
            }
            if progress.kind == .ate, !hasPhoto, FoodRow.fits(dish) {
                FoodRow(foods: dish.items, isGrowing: isLast)
            } else {
                HStack(spacing: 14) {
                    Group {
                        if hasPhoto { Plate(dish: dish) } else { LivingDot(size: 60) }
                    }
                    .frame(width: 60, height: 60)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
                    VStack(alignment: .leading, spacing: 4) {
                        if let name = piece.name { Text(name).display(.headline).transition(.opacity) } else { Bone(width: 150, height: 14) }
                        if piece.foods.isEmpty { Bone(width: 64) } else { kcal(dish).font(.subheadline).foregroundStyle(.muted) }
                        if piece.foods.isEmpty { Bone(width: 190) } else {
                            Text(dish.summary.uppercasedFirst).font(.subheadline).foregroundStyle(.muted).contentTransition(.opacity)
                        }
                    }
                }
            }
            Text(action).display(.headline).foregroundStyle(.muted).frame(maxWidth: .infinity, minHeight: 50).background(.soft, in: .capsule)
        }
    }

    private func kcal(_ dish: MealOption) -> some View {
        Text("\(Format.number(dish.kcal)) kcal").monospacedDigit().contentTransition(.numericText(value: Double(dish.kcal)))
    }
}

/// O lugar de um texto que ainda não chegou.
private struct Bone: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let width: CGFloat
    var height: CGFloat = 11
    @State private var isBright = false

    var body: some View {
        Capsule().fill(.soft).frame(width: width, height: height)
            .opacity(isBright ? 1 : 0.5)
            .frame(height: height + 5)
            .onAppear {
                guard !reduceMotion else { return isBright = true }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { isBright = true }
            }
    }
}

/// Uma comida num prato, com o desenho dela. Com um palpite, o prato fica em aberto.
struct FoodPlate: View {
    let emoji: String
    let label: String
    var isUnsure = false
    var size: CGFloat = 64

    var body: some View {
        VStack(spacing: 6) {
            Group {
                if isUnsure {
                    Circle().strokeBorder(Color.leaf, style: StrokeStyle(lineWidth: 2.5, dash: [5, 4]))
                        .overlay { Text("?").display(.title).foregroundStyle(.leaf) }
                } else {
                    Circle().fill(.white)
                        .overlay { Circle().strokeBorder(Color.line, lineWidth: 1) }
                        .overlay { Circle().fill(Color.ground).padding(size * 0.12) }
                        .overlay { Text(emoji).font(.system(size: size * 0.46)) }
                        .shadow(color: .ink.opacity(0.1), radius: 5, y: 3)
                }
            }
            .frame(width: size, height: size)
            Text(label).font(.footnote.weight(.semibold)).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.85)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}

/// As comidas de um prato sem foto, lado a lado.
struct FoodRow: View {
    let foods: [FoodPortion]
    var isUnsure = false
    /// Ainda vêm mais: o próximo lugar gira.
    var isGrowing = false

    /// Até quatro, todas com desenho.
    static func fits(_ dish: MealOption) -> Bool {
        (1...4).contains(dish.items.count) && dish.items.allSatisfy { FoodEmoji.of($0.name) != nil }
    }

    /// "1 pão francês", e não "1 unidade de pão francês".
    private func label(_ food: FoodPortion) -> String {
        food.amount.quantity == 1 && food.amount.unitText == "unidade" ? "1 \(food.name.lowercasedFirst)" : food.text.replacing("\u{A0}", with: " ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(Array(foods.enumerated()), id: \.offset) { _, food in
                FoodPlate(emoji: FoodEmoji.of(food.name) ?? "", label: label(food) + (isUnsure ? "?" : ""), isUnsure: isUnsure)
                    // Outra quantidade, e o prato sente.
                    .id("\(food.name) \(food.amount.text)")
                    .frame(maxWidth: .infinity)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
            if isGrowing, foods.count < 4 { LivingDot(size: 64).frame(maxWidth: .infinity).transition(.scale.combined(with: .opacity)) }
        }
    }
}
