import SwiftUI

enum AppTab: String, CaseIterable {
    case today = "Hoje"
    case menu = "Cardápio"
    case vitamins = "Vitaminas"

    fileprivate var symbol: String {
        switch self {
        case .today: "fork.knife"
        case .menu: "calendar"
        case .vitamins: "pills"
        }
    }
}

/// Só cor e peso marcam a aba: o verde cheio é do botão principal de cada tela.
struct TabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 6) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button { selection = tab } label: {
                    VStack(spacing: 3) {
                        Image(systemName: tab.symbol).font(.title3.weight(tab == selection ? .bold : .regular)).frame(height: 24)
                        Text(tab.rawValue).font(.caption.weight(tab == selection ? .bold : .medium))
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundStyle(tab == selection ? Color.leaf : .muted)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(tab == selection ? .isSelected : [])
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 4)
        .background(Color.ground)
    }
}
