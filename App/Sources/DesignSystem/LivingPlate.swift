import DietDomain
import SwiftUI

/// As cores da comida, misturando-se devagar. É a espera do ChatGPT no app inteiro.
struct Swirl: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Quanto mais rápido, mais vivo.
    var speed = 1.0

    static let colors: [Color] = [.tomato, .saffron, .avocado, .beet, .leaf]

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let time = (reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 3600)) * speed
            MeshGradient(
                width: 3, height: 3, points: points(time),
                colors: [.saffron, .tomato, .beet, .avocado, .cream, .saffron, .leaf, .avocado, .tomato])
                .rotationEffect(.radians(time * 0.35))
                // Ao girar, os cantos do quadrado ficam fora do círculo.
                .scaleEffect(1.42)
        }
        .clipShape(.circle)
        .accessibilityHidden(true)
    }

    /// Os cantos ficam presos; o meio e os lados passeiam, cada um no seu ritmo.
    private func points(_ time: Double) -> [SIMD2<Float>] {
        let wave = { (pace: Double, phase: Double) in Float(sin(time * pace + phase)) }
        return [
            [0, 0], [0.5 + 0.28 * wave(0.9, 0), 0], [1, 0],
            [0, 0.5 + 0.28 * wave(0.7, 1)], [0.5 + 0.3 * wave(1.1, 2), 0.5 + 0.3 * wave(0.8, 4)], [1, 0.5 + 0.28 * wave(1.0, 3)],
            [0, 1], [0.5 + 0.28 * wave(0.8, 5), 1], [1, 1],
        ]
    }
}

/// Um prato pequeno com a comida em movimento, no lugar de uma rodinha.
struct LivingDot: View {
    let size: CGFloat
    /// O prato de que ele nasce.
    var link: Namespace.ID?

    var body: some View {
        Swirl(speed: 1.8)
            .padding(size * 0.12)
            .background(.white, in: .circle)
            .shadow(color: .ink.opacity(0.14), radius: size * 0.1, y: size * 0.05)
            .modifier(Morph(link: link))
            .frame(width: size, height: size)
    }
}

/// O prato que o ChatGPT está calculando: primeiro passa pelo que a pessoa escreveu; depois cada alimento que chega ocupa
/// a parte dele na borda, e as calorias sobem.
struct LivingPlate: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let words: [String]
    let photo: UIImage?
    /// Os alimentos que já chegaram.
    let foods: [FoodPortion]
    /// Quantos já apareceram: se vierem todos de uma vez, ainda entram um a um.
    @State private var shown = 0
    @State private var word = 0

    /// O tempo entre um alimento e outro.
    static let beat = Duration.milliseconds(380)

    private var visible: [FoodPortion] { Array(foods.prefix(shown)) }

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            ZStack {
                Circle().fill(.white).shadow(color: .ink.opacity(0.16), radius: 24, y: 14)
                Circle().strokeBorder(Color.line.opacity(0.6), lineWidth: 1)
                shares.padding(size * 0.045)
                food.padding(size * 0.1)
                if photo == nil || !visible.isEmpty {
                    center(size)
                        .frame(width: size * 0.56, height: size * 0.56)
                        .glassEffect(.regular, in: .circle)
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                }
            }
            .frame(width: size, height: size)
            // Um alimento pousa, e o prato sente.
            .keyframeAnimator(initialValue: 1.0, trigger: reduceMotion ? 0 : shown) { view, scale in
                view.scaleEffect(scale)
            } keyframes: { _ in
                SpringKeyframe(1.035, duration: 0.12)
                SpringKeyframe(1, duration: 0.4, spring: .bouncy)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: shown)
        .task(id: foods.count) { await reveal() }
        .task { await wander() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Calculando")
        .accessibilityValue(visible.isEmpty ? "" : "\(visible.map(\.name).joinedInPortuguese), \(kcal) kcal")
        .accessibilityAddTraits(.updatesFrequently)
    }

    private var kcal: Int { MealOption(name: "", items: visible).kcal }

    // MARK: Partes

    @ViewBuilder private var food: some View {
        if let photo {
            Color.clear
                .overlay { Image(uiImage: photo).resizable().scaledToFill() }
                .overlay { Swirl(speed: 1.2).opacity(0.45).blendMode(.softLight) }
                .clipShape(.circle)
        } else {
            Swirl()
        }
    }

    /// A parte de cada alimento nas calorias, em volta do prato. Nenhum some por ser leve.
    private var shares: some View {
        let weights = visible.map { max($0.kcal, 12) }
        let total = max(weights.reduce(0, +), 1)
        return ZStack {
            ForEach(Array(weights.enumerated()), id: \.offset) { index, weight in
                let start = weights[..<index].reduce(0, +) / total
                let gap = weights.count > 1 ? 0.012 : 0
                Circle()
                    .trim(from: start + gap, to: max(start + weight / total - gap, start + gap + 0.004))
                    .stroke(Swirl.colors[index % Swirl.colors.count], style: StrokeStyle(lineWidth: 7, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .transition(.opacity)
            }
        }
        .animation(.spring(duration: 0.6), value: shown)
    }

    private func center(_ size: CGFloat) -> some View {
        ZStack {
            if let last = visible.last {
                VStack(spacing: 0) {
                    Text(Format.number(kcal))
                        .font(.system(size: size * 0.16, weight: .bold, design: .rounded))
                        .contentTransition(.numericText(value: Double(kcal)))
                    Text("kcal").font(.footnote.weight(.semibold)).foregroundStyle(.muted)
                    Text(last.name)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .id(shown)
                        .transition(.blurReplace)
                        .padding(.top, 4)
                }
                .transition(.blurReplace)
            } else if !words.isEmpty {
                Text(words[word % words.count].uppercasedFirst)
                    .display(.title3)
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .id(word)
                    .transition(.blurReplace)
            }
        }
        .minimumScaleFactor(0.6)
        .foregroundStyle(.ink)
        .padding(size * 0.05)
    }

    // MARK: Ritmo

    private func reveal() async {
        while shown < foods.count {
            withAnimation(.spring(duration: 0.5)) { shown += 1 }
            guard (try? await Task.sleep(for: Self.beat)) != nil else { return }
        }
    }

    private func wander() async {
        guard words.count > 1 else { return }
        while visible.isEmpty, (try? await Task.sleep(for: .seconds(1.5))) != nil {
            withAnimation(.smooth(duration: 0.5)) { word += 1 }
        }
    }
}
