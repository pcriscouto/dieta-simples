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
    let onImport: () -> Void

    private var weekday: Weekday { picked ?? model.today.weekday }

    var body: some View {
        let day = model.week[weekday.rawValue]
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ScreenHeader(title: "Cardápio") {
                    Button(action: onImport) {
                        Label("Importar", systemImage: "square.and.arrow.down").font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.pill(.filled, height: 44, fullWidth: false))
                }
                WeekStrip(selection: weekday) { picked = $0 }
                if model.diet?.plans.count ?? 0 > 1 { planPicker(selected: model.diary.plan(on: day)) }
                if let overview = model.diary.overview(of: day) {
                    content(overview)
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
                    Button(plan.name) { withAnimation(.snappy) { model.assign(plan, to: weekday) } }
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.pill(isOn ? .filled : .soft, height: 44, fullWidth: false))
                        .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
    }

    @ViewBuilder private func content(_ overview: DayOverview) -> some View {
        let plan = overview.plan
        let missing = model.diet?.dishes.filter { photos.image(of: $0) == nil } ?? []
        VStack(alignment: .leading, spacing: 16) {
            Text(
                "\(Format.number(overview.kcalGoal)) kcal, \(plan.proteinG(on: weekday)) g de proteína, \(Format.liters(plan.waterMl)) de água"
            )
            .font(.subheadline)
            .foregroundStyle(.muted)
            if !missing.isEmpty { PhotoRequestCard(missing: missing, onPick: review) }
        }
        VStack(spacing: 0) {
            ForEach(overview.meals) { entry in
                MealSection(meal: entry.meal, vitamins: entry.vitamins.map(\.vitamin.name)) { option in
                    model.prefer(option, for: entry.meal, in: plan)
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
