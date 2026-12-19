import ChatGPT
import DietApplication
import DietDomain
import SwiftUI

/// O Plano: a semana, as refeições de cada dia dela e, no fim, as vitaminas de hoje.
struct MenuView: View {
    @Environment(AppModel.self) private var model
    @Environment(PhotoLibrary.self) private var photos
    @Environment(ChatGPTSession.self) private var chatGPT
    /// Sem toque, o dia de hoje.
    @State private var picked: Weekday?
    @State private var sheet: Sheet?
    let onImport: () -> Void

    private enum Sheet: Identifiable {
        case plan, meal(Meal.ID), edit(MealEditing), photos, reminders, chatGPT, about, versions

        var id: String {
            switch self {
            case .plan: "cardápio"
            case .meal(let id): "refeição \(id)"
            case .edit(let editing): "editar \(editing.id)"
            case .photos: "fotos"
            case .reminders: "lembretes"
            case .chatGPT: "ChatGPT"
            case .about: "sobre"
            case .versions: "versões"
            }
        }
    }

    private var weekday: Weekday { picked ?? model.today.weekday }

    var body: some View {
        let plan = model.diary.weeklyPlan(on: weekday, today: model.today)
        let day = plan.map { DayOverview(plan: $0, weekday: weekday, log: DayLog()) }
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header.padding(.horizontal, 4)
                WeekStrip(selection: weekday) { picked = $0 }
                planTitle(plan).padding(.horizontal, 4)
                if let plan, let day { meals(of: day, plan) }
                VitaminsSection().padding(.top, 16).padding(.horizontal, 4)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 20)
        }
        .scrollIndicators(.hidden)
        // O que rola some suave por baixo do relógio.
        .overlay(alignment: .top) { TopFade() }
        .sheet(item: $sheet) { content(of: $0, day) }
    }

    private var header: some View {
        ScreenHeader(title: "Plano") {
            if model.diary.dietVersions.count > 1 {
                Button { sheet = .versions } label: {
                    Label("Versão \(model.diary.dietVersions.count)", systemImage: "clock.arrow.circlepath")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.leaf)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Color.card, in: .capsule)
                        .overlay { Capsule().strokeBorder(Color.line.opacity(0.8), lineWidth: 0.75) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Versão \(model.diary.dietVersions.count), ver versões")
            }
            Menu {
                Button("Importar dieta", systemImage: "square.and.arrow.down", action: onImport)
                Button("Lembretes", systemImage: "bell") { sheet = .reminders }
                if model.diary.dietVersions.count > 1 {
                    Button("Versões", systemImage: "clock.arrow.circlepath") { sheet = .versions }
                }
                if chatGPT.isConnected { Button("Conta do ChatGPT", systemImage: "person.crop.circle") { sheet = .chatGPT } }
                Button("Sobre o app", systemImage: "info.circle") { sheet = .about }
            } label: {
                Image(systemName: "ellipsis").font(.headline).foregroundStyle(.ink)
                    .frame(width: 44, height: 44).paperCircle()
            }
            .accessibilityLabel("Mais opções")
        }
    }

    /// O tipo do dia. Só é um botão quando há outro para escolher.
    @ViewBuilder private func planTitle(_ plan: DayPlan?) -> some View {
        let canSwitch = model.diet?.plans.count ?? 0 > 1 || plan == nil
        let title = VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(plan?.name ?? "Sem cardápio").dish(.title)
                if canSwitch { Image(systemName: "chevron.down").font(.subheadline.weight(.bold)).foregroundStyle(.leaf) }
            }
            Text(plan.map(summary) ?? "Escolha o cardápio de \(weekday.name.lowercased()).")
                .font(.subheadline)
                .foregroundStyle(.muted)
            if let plan { MacroRow(macros: plan.macros(on: weekday)).padding(.top, 8) }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .id(plan?.id)
        .transition(.opacity.combined(with: .offset(y: 6)))
        if canSwitch {
            Button { sheet = .plan } label: { title }.buttonStyle(.plain).accessibilityHint("Troca o cardápio do dia")
        } else {
            title.accessibilityElement(children: .combine)
        }
    }

    private func planDays(_ plan: DayPlan) -> [Weekday] { model.diet?.days(of: plan.id) ?? Weekday.allCases }

    private func summary(_ plan: DayPlan) -> String {
        "\(Format.number(plan.kcalPlanned(on: weekday))) kcal · \(Format.liters(plan.waterMl)) de água"
    }

    private func meals(of day: DayOverview, _ plan: DayPlan) -> some View {
        let missing = model.diet?.dishes.count { photos.image(of: $0) == nil } ?? 0
        return VStack(spacing: 10) {
            ForEach(day.meals) { entry in
                MenuMealCard(
                    meal: entry.meal, days: Format.mealDays(entry.meal.days, among: planDays(plan)),
                    vitamins: entry.vitamins.map(\.vitamin.name),
                    onEdit: {
                        sheet = .edit(MealEditing(
                            plan: plan, meal: entry.meal, dish: nil, planDays: planDays(plan), vitamins: model.diet?.allVitamins ?? []))
                    }) { sheet = .meal(entry.meal.id) }
            }
            Button { sheet = .edit(MealEditing(plan: plan, planDays: planDays(plan), vitamins: model.diet?.allVitamins ?? [])) } label: { Label("Adicionar refeição", systemImage: "plus") }
                .buttonStyle(.pill(.soft))
            if missing > 0 {
                Button { sheet = .photos } label: {
                    Label("Completar \(missing.counted("foto", "fotos"))", systemImage: "sparkles")
                }
                .buttonStyle(.pill(.soft))
            }
        }
        .font(.body.weight(.semibold))
    }

    @ViewBuilder private func content(of sheet: Sheet, _ day: DayOverview?) -> some View {
        switch sheet {
        case .plan: PlanSheet(weekday: weekday)
        case .meal(let id):
            if let plan = day?.plan, let entry = day?.meals.first(where: { $0.meal.id == id }) {
                MealSheet(meal: entry.meal, vitamins: entry.vitamins.map(\.vitamin.name)) { option in
                    model.edit("preferiu um prato") { $0.prefer(option: option, meal: id, plan: plan.id, today: $1) }
                } onEdit: { dish in
                    self.sheet = .edit(MealEditing(plan: plan, meal: entry.meal, dish: dish, planDays: planDays(plan), vitamins: model.diet?.allVitamins ?? []))
                }
            }
        case .edit(let editing): MealEditorView(editing, on: weekday)
        case .photos: PhotoRequestSheet(dishes: model.diet?.dishes ?? [])
        case .reminders: RemindersSheet()
        case .chatGPT: ChatGPTSheet()
        case .versions: VersionsSheet()
        case .about: AboutSheet()
        }
    }
}
