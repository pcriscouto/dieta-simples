import DietApplication
import DietDomain
import SwiftUI

/// Segunda etapa: conferir a dieta lida antes de usar.
struct ReviewStep: View {
    @Environment(PhotoLibrary.self) private var photos
    @Environment(AppModel.self) private var model
    @Environment(ReminderCenter.self) private var reminders
    @State private var isAddingPhotos = false
    /// Só na primeira dieta: depois, a escolha já foi feita e fica nos Lembretes.
    @State private var remindsOnUse = false
    let diet: Diet
    /// O que o ChatGPT precisou supor.
    let notes: [String]
    /// O que muda em relação à dieta de agora. Só quando ela veio de uma mudança.
    var news: [DietNews.Dish] = []
    /// Por que a correção não deu certo.
    let problem: ChatGPTProblem?
    let onRetry: (() -> Void)?
    let onUse: () -> Void
    /// `nil` quando não há um ChatGPT ligado para corrigir.
    let onCorrect: (() -> Void)?
    var backTitle = "Trazer outra"
    /// Vinda direto da leitura: os cartões saem da caixa, um de cada vez.
    var unboxes = false
    let onBack: () -> Void
    @State private var isOpen = false
    private var isShown: Bool { !unboxes || isOpen }

    var body: some View {
        ImportStep(title: "Confira e\ncomece.") {
            if let problem { ProblemCard(problem: problem, onRetry: onRetry).unboxed(0, isOpen: isShown) }
            if !news.isEmpty { NewsCard(news: news).unboxed(1, isOpen: isShown) }
            if !diet.dishes.isEmpty { dishes.unboxed(2, isOpen: isShown) }
            if !notes.isEmpty { NotesCard(notes: notes).unboxed(3, isOpen: isShown) }
            if let plan = diet.plans.first { DayPreview(plan: plan, days: diet.days(of: plan.id), isOnly: diet.plans.count == 1).unboxed(4, isOpen: isShown) }
            VStack(spacing: 0) {
                ForEach(diet.plans) { plan in
                    PlanSummary(plan: plan, days: diet.days(of: plan.id))
                }
            }
            .unboxed(5, isOpen: isShown)
            if !diet.daysWithoutPlan.isEmpty {
                Text("Sem cardápio: \(Format.days(diet.daysWithoutPlan)). Dá para escolher depois.")
                    .font(.subheadline.weight(.semibold))
                    .unboxed(6, isOpen: isShown)
            }
            HStack(spacing: 8) {
                fact(Format.liters(diet.plans.map(\.waterMl)), "de água por dia", background: .water)
                fact("\(diet.vitaminCount)", diet.vitaminCount == 1 ? "vitamina" : "vitaminas", background: .white)
            }
            .unboxed(7, isOpen: isShown)
            Text("As calorias são estimativas. Confira a dieta com quem acompanha você.")
                .font(.footnote)
                .foregroundStyle(.muted)
                .unboxed(8, isOpen: isShown)
        } actions: {
            if model.diary.wantsReminders == nil { remindersToggle }
            Button("Usar esta dieta", action: use).buttonStyle(.pill(.filled))
                .unboxed(9, isOpen: isShown, rises: false)
            if let onCorrect {
                Button("Pedir uma correção", action: onCorrect)
                    .font(.body.weight(.semibold))
                    .buttonStyle(.pill(.soft, height: 50))
            }
            Button(backTitle, action: onBack)
                .font(.callout.weight(.semibold))
                .buttonStyle(.pill(.plain, height: 44))
        }
        // Um instante depois de aparecer, para os cartões começarem dentro da caixa.
        .task {
            guard unboxes else { return }
            try? await Task.sleep(for: .milliseconds(60))
            isOpen = true
        }
        .sensoryFeedback(.impact(weight: .light), trigger: isOpen)
    }

    private var dishes: some View {
        let all = diet.dishes
        // As fotos por link só baixam quando a dieta passa a ser usada.
        let pictured = all.filter { photos.image(of: $0) != nil || $0.imageURL != nil }
        let missing = all.filter { !pictured.contains($0) }
        return VStack(alignment: .leading, spacing: 12) {
            count(all, pictured)
            if !missing.isEmpty {
                // Demora, então é opção: dá para usar a dieta já e criar depois, no Plano.
                Button { isAddingPhotos = true } label: {
                    Label("Completar \(missing.count.counted("foto", "fotos"))", systemImage: "sparkles")
                }
                .font(.body.weight(.semibold))
                .buttonStyle(.pill(.soft, height: 48))
            }
        }
        .sheet(isPresented: $isAddingPhotos) { PhotoRequestSheet(dishes: missing) }
    }

    private func count(_ all: [MealOption], _ pictured: [MealOption]) -> some View {
        HStack(spacing: 14) {
            HStack(spacing: -18) {
                ForEach(Array((pictured.isEmpty ? all : pictured).prefix(3).enumerated()), id: \.offset) { _, dish in
                    Plate(dish: dish).frame(width: 74).overlay { Circle().stroke(Color.ground, lineWidth: 3) }
                }
            }
            Text("\(all.count.counted("prato", "pratos")), \(pictured.count)\u{00A0}com\u{00A0}foto")
                .font(.body.weight(.semibold))
        }
    }

    /// A pergunta do iOS vem ao ligar, e não ao usar: assim ela tem a ver com o que a pessoa acabou de tocar.
    private var remindersToggle: some View {
        Toggle(isOn: Binding { remindsOnUse } set: { isOn in
            remindsOnUse = isOn
            guard isOn else { return }
            Task { if await !reminders.authorize() { remindsOnUse = false } }
        }) {
            Label("Avisar na hora das refeições", systemImage: "bell")
                .font(.body.weight(.semibold))
        }
        .tint(.leaf)
        .padding(.horizontal, 16)
        .frame(minHeight: 56)
        .background(.white, in: .rect(cornerRadius: 18))
    }

    private func use() {
        if remindsOnUse {
            model.edit("lembretes") { diary, _ in diary.setReminders(true) }
        }
        onUse()
        if remindsOnUse { model.refresh() }
    }

    private func fact(_ value: String, _ label: String, background: Color) -> some View {
        VStack(alignment: .leading) {
            Text(value).display(.title2)
            Text(label).font(.subheadline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(background, in: .rect(cornerRadius: 22))
        .accessibilityElement(children: .combine)
    }
}

private struct NewsCard: View {
    let news: [DietNews.Dish]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(news.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 14) {
                    Plate(dish: item.dish, symbol: item.meal.symbol).frame(width: 52)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("\(item.plan), \(Format.time(item.meal.minutes))").font(.subheadline.weight(.semibold)).foregroundStyle(.leaf)
                        Text(item.dish.name).display(.headline)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.white, in: .rect(cornerRadius: 22))
    }
}

private struct NotesCard: View {
    let notes: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Confira com atenção").display(.headline)
            ForEach(Array(notes.enumerated()), id: \.offset) { _, note in Text(note).font(.subheadline) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(.white, in: .rect(cornerRadius: 22))
    }
}

private struct PlanSummary: View {
    let plan: DayPlan
    let days: [Weekday]

    var body: some View {
        // Um cardápio sem dia fixo é resumido pela segunda-feira.
        let sample = days.first ?? .monday
        HStack(spacing: 14) {
            Image(systemName: plan.symbol).font(.title3).foregroundStyle(.leaf).frame(width: 30)
            VStack(alignment: .leading) {
                Text(plan.name).display(.headline)
                Text(Format.days(days)).font(.subheadline).foregroundStyle(.muted)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing) {
                Text(plan.meals(on: sample).count.counted("refeição", "refeições"))
                Text("\(Format.number(plan.kcalGoal(on: sample))) kcal")
            }
            .font(.subheadline)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .combine)
    }
}

/// Um dia do primeiro cardápio, refeição por refeição: o prato e, na mesma linha, as vitaminas que vão junto.
private struct DayPreview: View {
    let plan: DayPlan
    let days: [Weekday]
    /// Com um cardápio só, não precisa dizer qual é.
    let isOnly: Bool

    var body: some View {
        let day = DayOverview(plan: plan, weekday: days.first ?? .monday, log: DayLog())
        VStack(alignment: .leading, spacing: 0) {
            if !isOnly { Text("Um dia de \(plan.name.lowercasedFirst)").display(.headline).padding(.vertical, 8) }
            ForEach(day.meals) { entry in
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(Format.time(entry.meal.minutes)).font(.subheadline.weight(.semibold)).monospacedDigit().foregroundStyle(.leaf)
                        .frame(minWidth: 48, alignment: .leading)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(entry.meal.name).font(.subheadline).foregroundStyle(.muted)
                        line(entry)
                    }
                }
                .padding(.vertical, 9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .bottom) { if entry.id != day.meals.last?.id { Hairline() } }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(.white, in: .rect(cornerRadius: 22))
    }

    /// O nome do prato pode quebrar a linha; as vitaminas seguem logo depois dele.
    private func line(_ entry: DayOverview.MealEntry) -> Text {
        let vitamins = entry.vitamins.map(\.vitamin.name)
        let dish = Text(entry.option.name).font(.body.weight(.semibold))
        guard !vitamins.isEmpty else { return dish }
        return Text("\(dish)\(Text(" · \(vitamins.joinedInPortuguese)").font(.subheadline).foregroundStyle(.leaf))")
    }
}

extension View {
    /// Um cartão da conferência que sai da caixa: fechado, está mais baixo, menor, inclinado e apagado. Cada um sai um
    /// instante depois do anterior.
    func unboxed(_ order: Int, isOpen: Bool, rises: Bool = true) -> some View {
        modifier(Unboxed(order: order, isOpen: isOpen, rises: rises))
    }
}

private struct Unboxed: ViewModifier {
    let order: Int
    /// `false` antes da caixa abrir. Sem caixa, os cartões já começam no lugar.
    let isOpen: Bool
    let rises: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBoxed: Bool?

    func body(content: Content) -> some View {
        // Só a primeira vez conta: fora da caixa, o cartão não volta para ela.
        let boxed = isBoxed ?? !isOpen
        let tilt = order.isMultiple(of: 2) ? -3.0 : 2.5
        let moves = rises && !reduceMotion
        content
            .offset(y: boxed && moves ? 70 : 0)
            .scaleEffect(boxed && moves ? 0.9 : 1)
            .rotationEffect(.degrees(boxed && moves ? tilt : 0))
            .opacity(boxed ? 0 : 1)
            .onAppear { if isBoxed == nil { isBoxed = !isOpen } }
            .onChange(of: isOpen) { _, open in
                guard open, isBoxed == true else { return }
                let delay = 0.12 + Double(order) * 0.07
                withAnimation(reduceMotion ? .easeOut(duration: 0.25).delay(delay) : .spring(duration: 0.6, bounce: 0.35).delay(delay)) {
                    isBoxed = false
                }
            }
    }
}
