import DietDomain
import DietGlance
import SwiftUI
import WidgetKit

/// Na Central de Controle, na tela bloqueada e no botão de Ação.
struct DrinkControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "beber", provider: Today()) { moment in
            ControlWidgetButton(action: SlowWidgetTap(.drink)) {
                Label {
                    Text("+ \(WidgetAction.drinkMl) ml")
                    if let moment { Text("\(Format.liters(moment.day.waterMl)) hoje") }
                } icon: {
                    Image(systemName: "waterbottle.fill")
                }
            }
            .tint(.water)
        }
        .displayName("Beber água")
        .description("Soma 250 ml sem abrir o app.")
    }
}

struct EatControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "comi", provider: Today()) { moment in
            // Marca a refeição que está escrita, mesmo que a hora dela tenha passado.
            ControlWidgetButton(action: SlowWidgetTap(.eat(meal: moment?.meal?.id ?? "", day: moment?.day.key ?? ""))) {
                Label {
                    Text(moment != nil && moment?.meal == nil ? "Tudo feito" : "Comi")
                    if let meal = moment?.meal { Text(meal.name) }
                } icon: {
                    moment != nil && moment?.meal == nil ? Image(systemName: "checkmark") : Image(.prato)
                }
            }
            .tint(.leaf)
            .disabled(moment?.meal == nil)
        }
        .displayName("Comi")
        .description("Marca a refeição da vez sem abrir o app.")
    }
}

private struct Today: ControlValueProvider {
    var previewValue: Moment? { nil }

    func currentValue() async throws -> Moment? {
        // Um botão não volta sozinho depois da confirmação: ele já mostra a próxima refeição.
        GlanceFile.read().flatMap { Moment(Glance(days: $0.days), at: .now) }
    }
}
