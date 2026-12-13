import DietApplication
import DietDomain
import SwiftUI

struct VitaminsView: View {
    @Environment(AppModel.self) private var model
    @State private var isAdding = false
    @State private var removing: Vitamin?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ScreenHeader(title: "Vitaminas") {
                    Button { isAdding = true } label: {
                        Image(systemName: "plus").font(.headline).foregroundStyle(.white)
                            .frame(width: 44, height: 44).background(.leaf, in: .circle)
                    }
                    .accessibilityLabel("Adicionar vitamina")
                }
                if let day = model.todayOverview, !day.vitamins.isEmpty {
                    total(day)
                    ForEach(day.vitaminGroups, content: group)
                    Text("Os pontos são os dias desta semana, de segunda a domingo. Toque e segure para excluir uma vitamina.")
                        .font(.footnote)
                        .foregroundStyle(.muted)
                } else {
                    Text(model.todayOverview == nil ? "Hoje está sem cardápio." : "Nenhuma vitamina para hoje.")
                        .foregroundStyle(.muted)
                    Button("Adicionar vitamina") { isAdding = true }
                        .font(.headline)
                        .buttonStyle(.pill(.filled))
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $isAdding) { NewVitaminView(onAdd: model.addVitamin) }
        .confirmationDialog(
            "Excluir \(removing?.name ?? "")?",
            isPresented: Binding { removing != nil } set: { if !$0 { removing = nil } },
            titleVisibility: .visible, presenting: removing
        ) { vitamin in
            Button("Excluir", role: .destructive) { withAnimation { model.remove(vitamin) } }
        } message: { _ in
            Text("Ela sai de todos os cardápios e horários.")
        }
        .sensoryFeedback(.success, trigger: model.todayOverview?.takenCount)
    }

    private func total(_ day: DayOverview) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(day.takenCount)")
                .font(.system(size: 72, weight: .semibold, design: .rounded))
                .foregroundStyle(.leaf)
                .contentTransition(.numericText(value: Double(day.takenCount)))
            Text("de \(day.vitamins.count) tomadas hoje").display(.headline)
        }
        .accessibilityElement(children: .combine)
    }

    private func group(_ group: DayOverview.VitaminGroup) -> some View {
        VStack(spacing: 6) {
            HStack {
                Text(group.title).display(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                Text(Format.time(group.minutes)).display(.callout)
            }
            .padding(.bottom, 2)
            ForEach(group.entries) { entry in
                VitaminRow(
                    entry: entry, week: model.week.map { model.diary.isTaken(entry.id, on: $0) },
                    onToggle: { model.toggle(entry) }, onRemove: { removing = entry.vitamin })
            }
        }
    }
}
