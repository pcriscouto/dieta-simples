import DietApplication
import DietDomain
import SwiftUI

struct MenuView: View {
    @Environment(AppModel.self) private var model
    @Environment(PhotoLibrary.self) private var photos
    /// Sem toque, o dia de hoje.
    @State private var picked: Weekday?
    @State private var sheet: (draft: PhotoDraft, dishes: [MealOption?])?
    @State private var isUnreadable = false
    @State private var editing: MealEditing?
    @State private var pending: PendingSwitch?
    @State private var isShowingReminders = false
    let onImport: () -> Void

    private var weekday: Weekday { picked ?? model.today.weekday }

    var body: some View {
        let plan = model.diary.weeklyPlan(on: weekday, today: model.today)
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ScreenHeader(title: "Cardápio") {
                    Menu {
                        Button("Importar dieta", systemImage: "square.and.arrow.down", action: onImport)
                        Button("Lembretes", systemImage: "bell") { isShowingReminders = true }
                    } label: {
                        Image(systemName: "ellipsis").font(.headline).foregroundStyle(.ink)
                            .frame(width: 44, height: 44).background(.white, in: .circle)
                    }
                    .accessibilityLabel("Mais opções")
                }
                WeekStrip(selection: weekday) { picked = $0 }
                if model.diet?.plans.count ?? 0 > 1 { planPicker(selected: plan) }
                if let plan {
                    content(DayOverview(plan: plan, weekday: weekday, log: DayLog()))
                } else {
                    Text("Nenhum cardápio para \(weekday.name.lowercased()). Escolha um acima.")
                        .foregroundStyle(.muted)
                }
            }
            .padding(20)
        }
        .scrollIndicators(.hidden)
        .fullScreenCover(isPresented: Binding { sheet != nil } set: { if !$0 { sheet = nil } }) {
            if let sheet {
                PhotoSheetView(image: sheet.draft.image, dishes: sheet.dishes) { crops async throws(PhotoLibrary.Failure) in
                    try await photos.set(sheet.draft.content, crops: crops)
                }
            }
        }
        .sheet(isPresented: $isShowingReminders) { RemindersSheet() }
        .sheet(item: $editing) { MealEditorView($0, on: weekday) }
        .alert("Não consegui usar essa imagem", isPresented: $isUnreadable) {
        } message: {
            Text("Tente outra imagem.")
        }
    }

    private func review(_ content: Data?, dishes: [MealOption?]) {
        Task {
            if let draft = await PhotoDraft(content) { sheet = (draft, dishes) } else { isUnreadable = true }
        }
    }

    private func planPicker(selected: DayPlan?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("\(weekday.name) é dia de").display(.headline)
            FlowLayout {
                ForEach(model.diet?.plans ?? []) { plan in
                    let isOn = plan.id == selected?.id
                    Button(plan.name) { pick(plan) }
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.pill(isOn ? .filled : .soft, height: 44, fullWidth: false))
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .confirmSwitch($pending) { assign($0) }
        }
    }

    private func pick(_ plan: DayPlan) {
        let lost = model.preview { $0.assignPlan(plan.id, to: weekday, today: $1) }
        if lost.isEmpty { assign(plan) } else { pending = PendingSwitch(plan: plan, lost: lost) }
    }

    private func assign(_ plan: DayPlan) {
        withAnimation(.snappy) { model.edit("mudou a semana") { $0.assignPlan(plan.id, to: weekday, today: $1) } }
    }

    @ViewBuilder private func content(_ overview: DayOverview) -> some View {
        let plan = overview.plan
        let missing = model.diet?.dishes.filter { photos.image(of: $0) == nil } ?? []
        VStack(alignment: .leading, spacing: 16) {
            Text(
                "\(Format.number(plan.kcalPlanned(on: weekday))) kcal e \(plan.proteinG(on: weekday)) g de proteína com os pratos escolhidos. \(Format.liters(plan.waterMl)) de água."
            )
            .font(.subheadline)
            .foregroundStyle(.muted)
            if !missing.isEmpty { PhotoRequestCard(request: PhotoRequest(missing: missing), onPick: review) }
        }
        VStack(spacing: 0) {
            ForEach(overview.meals) { entry in
                MealSection(meal: entry.meal, vitamins: entry.vitamins.map(\.vitamin.name)) { option in
                    model.edit("preferiu um prato") {
                        $0.prefer(option: option, meal: entry.meal.id, plan: plan.id, today: $1)
                    }
                } onEdit: { dish in
                    editing = MealEditing(plan: plan, meal: entry.meal, dish: dish)
                }
            }
            Button { editing = MealEditing(plan: plan) } label: {
                Label("Adicionar refeição", systemImage: "plus")
            }
            .font(.body.weight(.semibold))
            .buttonStyle(.pill(.soft))
            .padding(.top, 20)
        }
    }
}
