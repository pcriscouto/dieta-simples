import SwiftUI

enum AppTab: String {
    case today = "Hoje"
    case menu = "Cardápio"
    case vitamins = "Vitaminas"
    /// Só com o ChatGPT ligado ao app.
    case chat = "Conversa"

    var label: some View {
        Label { Text(rawValue) } icon: {
            switch self {
            case .today: Image(.prato)
            case .menu: Image(systemName: "calendar")
            case .vitamins: Image(systemName: "pills")
            case .chat: Image(systemName: "bubble")
            }
        }
    }
}
