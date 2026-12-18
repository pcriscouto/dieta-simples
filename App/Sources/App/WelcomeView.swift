import DietApplication
import DietDomain
import DietExchange
import SwiftUI

/// A primeira tela: os três jeitos de começar, já à vista, e o exemplo para quem só quer ver.
struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    let onStart: (Start) -> Void

    enum Start {
        /// A dieta do nutricionista: PDF, foto ou texto.
        case mine
        case create
        case otherAI
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Spacer(minLength: 12)
            Image(.logo).resizable().scaledToFit()
                .frame(maxWidth: 120)
                .padding(.bottom, 8)
                .accessibilityHidden(true)
            Text("Sua dieta,\ntodo dia.").display(.largeTitle).accessibilityAddTraits(.isHeader)
            Text("Traga a sua ou monte uma agora. O app segue com você, refeição por refeição.").foregroundStyle(.muted)
            Spacer(minLength: 12)
            VStack(spacing: 8) {
                ChoiceRow(title: "Tenho minha dieta", detail: "Do nutricionista: PDF, foto ou texto", symbol: "doc.text", isOn: true) {
                    onStart(.mine)
                }
                .accessibilityRemoveTraits(.isSelected)
                ChoiceRow(title: "Montar do zero", detail: "Seis perguntas rápidas", symbol: "checklist") { onStart(.create) }
                ChoiceRow(title: "Usar outra IA", detail: "Claude, Gemini ou a que você já usa", symbol: "bubble") { onStart(.otherAI) }
            }
            Button("Experimentar com um exemplo") { model.edit("usou o exemplo") { $0.use(.example, today: $1) } }
                .font(.callout.weight(.semibold))
                .buttonStyle(.pill(.plain))
        }
        .multilineTextAlignment(.leading)
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
