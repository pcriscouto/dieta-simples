import DietGlance
import SwiftUI
import WidgetKit

struct DietEntry: TimelineEntry {
    let date: Date
    /// `nil` sem dieta ou depois de muitos dias sem abrir o app.
    let moment: Moment?
}

/// Lê o resumo gravado pelo app e prevê as próximas horas. Quando elas acabam, o iOS pede outras.
struct DietTimeline: TimelineProvider {
    private static let hours = 6
    /// Uma imagem a cada quarto de hora, para o sol andar.
    var followsSun = false

    func placeholder(in context: Context) -> DietEntry { entry(.sample(), at: .now) }

    func getSnapshot(in context: Context, completion: @escaping (DietEntry) -> Void) {
        let real = GlanceFile.read().map { entry($0, at: .now) }
        // Na galeria, quem ainda não tem dieta vê um exemplo.
        completion(real?.moment == nil && context.isPreview ? entry(.sample(), at: .now) : real ?? DietEntry(date: .now, moment: nil))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DietEntry>) -> Void) {
        let glance = GlanceFile.read() ?? Glance(days: [])
        let dates = glance.dates(from: .now, hours: Self.hours, followsSun: followsSun)
        let end = Date.now.addingTimeInterval(Double(Self.hours) * 3600)
        completion(Timeline(entries: dates.map { entry(glance, at: $0) }, policy: .after(end)))
    }

    private func entry(_ glance: Glance, at date: Date) -> DietEntry { DietEntry(date: date, moment: Moment(glance, at: date)) }
}

/// O que todo widget da Tela de Início tem em comum.
struct DietWidget<Content: View>: WidgetConfiguration {
    let kind: String
    let name: LocalizedStringKey
    let about: LocalizedStringKey
    let families: [WidgetFamily]
    var followsSun = false
    @ViewBuilder let content: (Moment) -> Content

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: DietTimeline(followsSun: followsSun)) { entry in
            Group {
                if let moment = entry.moment { content(moment) } else { Unavailable() }
            }
            .widgetURL(.today)
        }
        .configurationDisplayName(name)
        .description(about)
        .supportedFamilies(families)
        .contentMarginsDisabled()
    }
}

/// Sem dieta, ou com o resumo vencido.
private struct Unavailable: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .accessoryInline, .accessoryRectangular: Text("Abra o app para ver seu dia")
            case .accessoryCircular: Image(systemName: "fork.knife").font(.title2)
            default:
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "fork.knife").font(.title2.weight(.medium)).foregroundStyle(.leaf)
                    Text("Abra o app para ver seu dia").font(.headline).fontDesign(.rounded).foregroundStyle(.ink)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .padding(16)
            }
        }
        .containerBackground(.white, for: .widget)
    }
}
