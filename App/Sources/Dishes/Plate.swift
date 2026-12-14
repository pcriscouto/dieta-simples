import DietApplication
import DietDomain
import SwiftUI

/// A foto do prato, sempre redonda.
struct Plate: View {
    @Environment(PhotoLibrary.self) private var photos
    let dish: MealOption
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
                        Image(systemName: "fork.knife")
                            .font(.system(size: proxy.size.width * 0.26, weight: .light))
                            .foregroundStyle(.muted)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .clipShape(.circle)
            .task(id: source) {
                guard let source, source.loaded == nil, let image = await source.load() else { return }
                loaded = (source, image)
            }
            .accessibilityHidden(true)
    }
}
