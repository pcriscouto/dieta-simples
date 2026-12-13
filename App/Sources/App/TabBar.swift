import SwiftUI

enum AppTab: String, CaseIterable {
    case today = "Hoje"
    case menu = "Cardápio"
    case vitamins = "Vitaminas"
}

struct TabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(spacing: 6) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Button(tab.rawValue) { selection = tab }
                    .display(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .buttonStyle(.pill(tab == selection ? .filled : .plain, height: 50))
                    .accessibilityAddTraits(tab == selection ? .isSelected : [])
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .background(Color.ground)
        .overlay(alignment: .top) { Hairline() }
    }
}
