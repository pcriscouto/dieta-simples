import DietApplication
import DietDomain
import SwiftUI

/// A foto do prato, sempre redonda.
struct Plate: View {
    @Environment(PhotoLibrary.self) private var photos
    let dish: MealOption

    var body: some View {
        Color.soft
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image = photos.image(of: dish) {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    GeometryReader { proxy in
                        Image(systemName: "fork.knife")
                            .font(.system(size: proxy.size.width * 0.26, weight: .light))
                            .foregroundStyle(.muted)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
            .clipShape(.circle)
            .accessibilityHidden(true)
    }
}
