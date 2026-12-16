import DietApplication
import DietDomain
import SwiftUI

struct VitaminsView: View {
    @Environment(AppModel.self) private var model
    @State private var isAdding = false
    @State private var isEditing = false
    @State private var removing: Vitamin?
    @State private var unmarking: Unmark?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ScreenHeader(title: "Vitaminas") {
                    if model.todayOverview?.vitamins.isEmpty == false {
                        Button(isEditing ? "Pronto" : "Editar") { withAnimation(.snappy) { isEditing.toggle() } }
                            .font(.callout.weight(.semibold))
                            .buttonStyle(.pill(.white, height: 44, fullWidth: false))
                    }
                    Button { isAdding = true } label: {
                        Image(systemName: "plus").font(.headline).foregroundStyle(.white)
                            .frame(width: 44, height: 44).background(.leaf, in: .circle)
                    }
                    .accessibilityLabel("Adicionar vitamina")
                }
                if let day = model.todayOverview, !day.vitamins.isEmpty {
                    total(day)
                    ForEach(day.vitaminGroups, content: group)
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
        .sheet(isPresented: $isAdding) {
            NewVitaminView(times: model.diet?.vitaminTimes ?? []) { name, dose, moment in
                model.edit("adicionou vitamina") { $0.addVitamin(name: name, dose: dose, at: moment, today: $1) }
            }
        }
        .onChange(of: model.todayOverview?.vitamins.isEmpty) { _, isEmpty in if isEmpty != false { isEditing = false } }
        .onDisappear { isEditing = false }
        .confirmationDialog(
            "Excluir \(removing?.name ?? "")?",
            isPresented: Binding { removing != nil } set: { if !$0 { removing = nil } },
            titleVisibility: .visible, presenting: removing
        ) { vitamin in
            Button("Excluir", role: .destructive) {
                withAnimation { model.edit("excluiu vitamina") { $0.removeVitamin(vitamin, today: $1) } }
            }
        } message: { _ in
            Text("Ela sai de todos os cardápios e horários a partir de hoje. Os dias anteriores não mudam.")
        }
        .confirmUnmark($unmarking)
        // Só ao marcar, como nas refeições.
        .sensoryFeedback(trigger: model.todayOverview?.takenCount ?? 0) { old, new in new > old ? .success : nil }
    }

    private func toggle(_ entry: DayOverview.VitaminEntry) {
        let today = model.today
        let change = { model.edit("vitamina") { diary, _ in diary.toggleVitamin(entry, on: today) } }
        if entry.isTaken { unmarking = Unmark(name: entry.vitamin.name, action: change) } else { change() }
    }

    private func total(_ day: DayOverview) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(day.takenCount)")
                .font(.system(size: 72, weight: .semibold, design: .rounded))
                .foregroundStyle(.leaf)
                .contentTransition(.numericText(value: Double(day.takenCount)))
            Text("de \(day.vitamins.count) \(day.vitamins.count == 1 ? "tomada" : "tomadas") hoje").display(.headline)
        }
        .accessibilityElement(children: .combine)
    }

    private func group(_ group: DayOverview.VitaminGroup) -> some View {
        VStack(spacing: 6) {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text(group.title).display(.headline).accessibilityAddTraits(.isHeader)
                    Text(Format.time(group.minutes)).font(.subheadline).foregroundStyle(.muted)
                }
                Spacer()
                if group.entries.count > 1, !group.isTaken, !isEditing {
                    Button("Tomei todas") {
                        withAnimation(.snappy) {
                            model.edit("tomou todas") { $0.complete(meal: nil, vitamins: group.entries.map(\.id), on: $1) }
                        }
                    }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.leaf)
                        .frame(minHeight: 44)
                        .accessibilityLabel("Tomei todas, \(group.title)")
                }
            }
            .padding(.bottom, 2)
            ForEach(group.entries) { entry in
                VitaminRow(
                    entry: entry, week: model.week.map { model.diary.isTaken(entry, on: $0) },
                    today: model.today.weekday.rawValue, isEditing: isEditing,
                    onToggle: { toggle(entry) }, onRemove: { removing = entry.vitamin })
            }
        }
    }
}
