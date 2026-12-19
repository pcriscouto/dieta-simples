import SwiftUI

enum AppTab: String {
    case today = "Hoje"
    /// O cardápio da semana e as vitaminas, numa aba só.
    case menu = "Plano"

    var label: some View {
        Label { Text(rawValue) } icon: { icon }
    }

    @ViewBuilder var icon: some View {
        switch self {
        case .today: Image(.prato)
        case .menu: Image(systemName: "calendar")
        }
    }
}
