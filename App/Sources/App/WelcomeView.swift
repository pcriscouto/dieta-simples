import DietApplication
import DietDomain
import DietExchange
import SwiftUI

struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    let onImport: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            Plate(dish: Diet.example.plans[0].meals[2].options[0])
                .frame(maxWidth: 260)
                .padding(.bottom, 20)
            Text("Sua dieta,\num prato por vez.").display(.largeTitle)
            Text("Refeições, água e vitaminas do dia.").foregroundStyle(.muted)
            Spacer()
            Button("Importar minha dieta", action: onImport)
                .display(.title3)
                .buttonStyle(.pill(.filled))
            Button("Experimentar com um exemplo") { model.edit("usou o exemplo") { $0.use(.example, today: $1) } }
                .font(.callout.weight(.semibold))
                .buttonStyle(.pill(.plain))
        }
        .multilineTextAlignment(.center)
        .padding(20)
        .frame(maxWidth: .infinity)
    }
}
