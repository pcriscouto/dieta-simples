import DietApplication
import DietDomain
import DietExchange
import SwiftUI

/// A foto do prato, sempre redonda. Sem foto, o desenho da comida, o mesmo da Conversa; sem desenho, um ícone.
struct Plate: View {
    @Environment(PhotoLibrary.self) private var photos
    let dish: MealOption
    /// O ícone (SF Symbols) de quando não há foto: numa lista do dia, o do momento da refeição.
    var symbol = "fork.knife"
    @State private var loaded: (source: DishImage, image: UIImage)?

    var body: some View {
        let source = photos.image(of: dish)
        Color.soft
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image = source?.loaded ?? (loaded?.source == source ? loaded?.image : nil) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if source == nil {
                    GeometryReader { proxy in
                        Group {
                            if let emoji = FoodEmoji.of(dish) {
                                Text(emoji).font(.system(size: proxy.size.width * 0.42))
                            } else {
                                Image(systemName: symbol)
                                    .font(.system(size: proxy.size.width * 0.36, weight: .medium))
                                    .foregroundStyle(.leaf)
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.ground, in: .circle.inset(by: proxy.size.width * 0.05))
                    }
                }
            }
            .clipShape(.circle)
            .task(id: source) {
                // Guarda mesmo a que já estava pronta: outra tela pode tê-la carregado depois do primeiro desenho deste prato,
                // e o cache, que não avisa ninguém, pode esvaziar a qualquer momento.
                guard let source, let image = await source.load(), !Task.isCancelled else { return }
                loaded = (source, image)
            }
            .accessibilityHidden(true)
    }
}
