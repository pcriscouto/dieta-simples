import DietApplication
import DietDomain
import SwiftUI

/// As versões da dieta, da atual à primeira. Cada mudança no plano vale de um dia em diante; os anteriores ficam com a sua.
struct VersionsSheet: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let versions = Array(model.diary.dietVersions.enumerated()).reversed()
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Versões").display(.largeTitle).accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(Array(versions), id: \.offset) { index, version in
                        row(number: index + 1, version, isCurrent: index == versions.first?.offset)
                        if index > 0 { Divider().padding(.leading, 64) }
                    }
                }
                .background(Color.card, in: .rect(cornerRadius: 22))
            }
            .padding(20)
            .padding(.top, 12)
        }
        .scrollIndicators(.hidden)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.ground)
        .foregroundStyle(.ink)
    }

    private func row(number: Int, _ version: DietVersion, isCurrent: Bool) -> some View {
        HStack(spacing: 14) {
            Text("\(number)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(isCurrent ? .white : .leaf)
                .frame(width: 34, height: 34)
                .background(isCurrent ? Color.leaf : .soft, in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(since(version)).font(.headline)
                Text(details(version.diet)).font(.subheadline).foregroundStyle(.muted)
            }
            Spacer(minLength: 8)
            if isCurrent { Text("Atual").font(.subheadline.weight(.semibold)).foregroundStyle(.leaf) }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Versão \(number), \(since(version))\(isCurrent ? ", atual" : "")")
    }

    private func since(_ version: DietVersion) -> String {
        guard let day = CalendarDay(key: version.since) else { return "Desde o começo" }
        return "Desde \(day.number) de \(day.monthName.lowercased())"
    }

    private func details(_ diet: Diet) -> String {
        let meals = Set(diet.plans.flatMap(\.meals).map(\.id)).count
        return "\(diet.plans.count.counted("cardápio", "cardápios")) · \(meals.counted("refeição", "refeições")) · \(diet.vitaminCount.counted("vitamina", "vitaminas"))"
    }
}
