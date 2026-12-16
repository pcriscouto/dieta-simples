import Accessibility
import DietApplication
import DietDomain
import SwiftUI

struct TodayView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Muda quando a pessoa toca na aba já aberta.
    let returns: Int
    /// Dia aberto para corrigir; sem ele, hoje.
    @State private var picked: CalendarDay?
    /// Refeição aberta pelo toque ou pelo gesto; sem ela, a da vez.
    @State private var opened: DayOverview.MealEntry.ID?
    @State private var sheet: Sheet?
    @State private var unmarking: Unmark?
    @State private var undo: MealUndo?
    @State private var isOfferingReminders = false
    /// A primeira refeição foi marcada: a oferta espera o prato pousar.
    @State private var isOfferDue = false
    /// Abertas pelo toque no número delas.
    @State private var isShowingCalories = false
    @State private var places = PlatePlaces()
    @State private var landing: Landing?
    /// Altura visível acima da água. O cartão da refeição ocupa o que sobra dela; se não couber, a tela rola.
    @State private var height = 600.0
    /// Num iPhone baixo, como o SE, tudo encolhe um pouco para os botões caberem sem rolar.
    private var isCompact: Bool { height < 500 }

    private enum Sheet: Identifiable {
        case day, history, water, reminders
        case change(DayOverview.MealEntry)
        case other(DayOverview.MealEntry)

        var id: String {
            switch self {
            case .day: "day"
            case .history: "history"
            case .water: "water"
            case .reminders: "reminders"
            case .change(let entry): "change-\(entry.id)"
            case .other(let entry): "other-\(entry.id)"
            }
        }
    }

    var body: some View {
        let state = model.todayState(on: picked, opened: opened)
        VStack(spacing: 10) {
            ScrollView {
                VStack(spacing: 10) {
                    header(state)
                    if !state.isToday { backToToday }
                    if let overview = state.overview {
                        DayStrip(
                            meals: overview.meals, selection: state.focus?.id, forgotten: state.forgotten, size: isCompact ? 50 : 62, places: places, landing: landing?.meal
                        ) { entry in
                            withAnimation(.spring(duration: 0.4)) { opened = entry.id }
                        }
                        pager(state, overview)
                    } else {
                        noPlan(isToday: state.isToday)
                    }
                }
                .padding(.horizontal, 16)
                .frame(minHeight: height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .onGeometryChange(for: Double.self) { $0.size.height } action: { height = $0 }
            WaterCard(amount: state.waterMl, goal: state.waterGoalMl, isCompact: isCompact) { drink($0, on: state.day) } onOpen: { sheet = .water }
                // Desfazer o gole de um dia não pode mexer em outro.
                .id(state.day)
                .padding(.horizontal, 16)
        }
        .padding(.top, 4)
        .padding(.bottom, 8)
        // Atrás das calorias, a tela sai de foco.
        .blur(radius: isShowingCalories ? 10 : 0)
        .accessibilityHidden(isShowingCalories)
        .overlay { if let landing { LandingPlate(landing: landing) { land(landing) }.id(landing.id) } }
        .coordinateSpace(.named(PlatePlaces.space))
        .overlay(alignment: .top) { if let overview = state.overview { calories(overview) } }
        .confirmUnmark($unmarking)
        .sheet(item: $sheet, onDismiss: settleReminders) { content(of: $0, state) }
        .onChange(of: model.today) { (picked, opened, sheet, undo, isShowingCalories) = (nil, nil, nil, nil, false) }
        .onChange(of: returns) {
            showCalories(false)
            pick(model.today)
        }
        // Voltar de outra aba é voltar para hoje.
        .onDisappear { (picked, opened, undo, landing, isShowingCalories, isOfferDue) = (nil, nil, nil, nil, false, false) }
        .task(id: UndoTimer(undo: undo?.id, isPaused: sheet != nil)) { await expireUndo() }
        .task(id: isOfferDue) { await offerReminders() }
        // Só ao marcar: trocar de dia também muda a conta, mas não é uma conquista.
        .sensoryFeedback(trigger: Mark(day: state.day, count: state.overview?.eatenCount ?? 0)) { old, new in
            old.day == new.day && new.count > old.count ? .success : nil
        }
    }

    private struct Mark: Equatable {
        let day: CalendarDay
        let count: Int
    }

    // MARK: Partes

    private func header(_ state: TodayState) -> some View {
        TodayHeader(title: state.title, shortTitle: state.shortTitle, day: state.overview, plans: state.plans, isHidden: isShowingCalories) {
            sheet = .history
        } onPlan: {
            sheet = .day
        } onCalories: {
            showCalories(true)
        }
            .opacity(undo == nil ? 1 : 0)
            .accessibilityHidden(undo != nil)
            .overlay {
                if let undo {
                    UndoBar(undo: undo, isTaken: isTaken(undo)) { take(undo) } onUndo: { revert(undo) }
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: undo)
    }

    /// Um toque em qualquer lugar fecha.
    @ViewBuilder private func calories(_ day: DayOverview) -> some View {
        ZStack(alignment: .top) {
            if isShowingCalories {
                Button { showCalories(false) } label: { Color.ground.opacity(0.45).ignoresSafeArea() }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Fechar calorias")
                    .transition(.opacity)
                CaloriesPanel(day: day)
                    .padding(.horizontal, 16)
                    .contentShape(.rect)
                    .onTapGesture { showCalories(false) }
                    // Cresce do número tocado, e fica opaco logo: o que está atrás não se mistura.
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .scale(scale: 0.3, anchor: UnitPoint(x: 0.94, y: 0.06)).combined(with: .opacity.animation(.easeOut(duration: 0.14))))
            }
        }
        .accessibilityAction(.escape) { showCalories(false) }
    }

    private func showCalories(_ isOn: Bool) {
        withAnimation(.spring(duration: isOn ? 0.45 : 0.3, bounce: isOn ? 0.18 : 0)) { isShowingCalories = isOn }
    }

    private var backToToday: some View {
        Button { pick(model.today) } label: {
            Label("Voltar para hoje", systemImage: "arrow.uturn.backward").font(.subheadline.weight(.semibold))
        }
        .buttonStyle(.pill(.white, height: 44))
    }

    private func pager(_ state: TodayState, _ overview: DayOverview) -> some View {
        // Voltar para a refeição da vez é como não ter aberto nenhuma: ela continua seguindo a hora.
        let selection = Binding { state.focus?.id } set: { opened = $0 == state.turn?.id ? nil : $0 }
        return MealPager(meals: overview.meals, selection: selection, hasEnding: state.ending != nil) { entry in
            card(entry, on: state.day)
        } ending: {
            if let ending = state.ending {
                EndingCard(ending: ending, day: overview, repeated: state.repeatedDoses) { vitamin in
                    edit("vitamina") { $0.toggleVitamin(vitamin, on: state.day) }
                } onAll: {
                    edit("tomou todas") { $0.complete(meal: nil, vitamins: overview.pendingVitamins.map(\.id), on: state.day) }
                }
            }
        }
        // Outro dia ou outro cardápio: outras páginas, sem deslizar entre elas.
        .id("\(state.day)-\(overview.plan.id)")
        // Até a borda da tela, por cima da margem das outras partes.
        .padding(.horizontal, -16)
    }

    private func card(_ entry: DayOverview.MealEntry, on day: CalendarDay) -> some View {
        MealCard(
            entry: entry, isCompact: isCompact, places: places, isLanding: landing?.meal == entry.id,
            onToggle: { toggle(entry, on: day) }, onChange: { sheet = .change(entry) },
            onVitamins: {
                let change = { edit("vitamina") { $0.toggleVitamins(of: entry, on: day) } }
                if entry.pendingVitamins.isEmpty {
                    unmarking = Unmark(name: entry.vitamins.map(\.vitamin.name).joinedInPortuguese, action: change)
                } else {
                    change()
                }
            })
    }

    private func noPlan(isToday: Bool) -> some View {
        VStack(spacing: 12) {
            Text(isToday ? "Sem cardápio hoje" : "Sem cardápio neste dia").display(.title)
            Text("Escolha um para seguir só \(isToday ? "hoje" : "nele").").foregroundStyle(.muted)
            Button("Escolher cardápio") { sheet = .day }
                .font(.headline)
                .buttonStyle(.pill(.filled))
        }
        .multilineTextAlignment(.center)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white, in: .rect(cornerRadius: 32))
    }

    @ViewBuilder private func content(of sheet: Sheet, _ state: TodayState) -> some View {
        let day = state.day
        switch sheet {
        case .day: DaySheet(day: day)
        case .history: HistorySheet(day: day, onFix: pick)
        case .water:
            let plan = state.isToday ? state.overview?.plan : nil
            WaterSheet(amount: state.waterMl, goal: plan?.waterMl, plan: state.plans.count > 1 ? plan?.name : nil) {
                drink($0, on: day)
            } onGoal: { goal in
                if let plan { model.edit("mudou a meta de água") { $0.setWaterGoal(goal, plan: plan.id, today: $1) } }
            }
        case .reminders: RemindersSheet()
        case .change(let entry):
            ChangeMealSheet(entry: entry) { option in
                opened = entry.id
                withAnimation(.spring(duration: 0.4)) {
                    edit("trocou o prato") { $0.choose(option: option, for: entry, on: day) }
                }
            } onOther: {
                self.sheet = .other(entry)
            } onSkip: {
                settle(entry, "pulou", on: day) { $0.skipMeal(entry.id, on: day) }
            }
        case .other(let entry):
            OtherMealView(entry: entry) { dish in
                settle(entry, "comeu outra coisa", on: day) { $0.eat(dish, insteadOf: entry, on: day) }
            }
        }
    }

    // MARK: Ações

    private func edit(_ action: String, _ body: (inout Diary) -> Void) { model.edit(action) { diary, _ in body(&diary) } }

    private func drink(_ ml: Int, on day: CalendarDay) { edit("água") { $0.addWater(ml, on: day) } }

    private func pick(_ day: CalendarDay) {
        withAnimation(.snappy) {
            picked = day == model.today ? nil : day
            (opened, undo) = (nil, nil)
        }
    }

    private func toggle(_ entry: DayOverview.MealEntry, on day: CalendarDay) {
        guard entry.isSettled else {
            takeOff(entry)
            settle(entry, "refeição", on: day) { $0.toggleMeal(entry, on: day) }
            isOfferDue = model.diary.wantsReminders == nil
            return
        }
        let change = {
            opened = entry.id
            undo = nil
            edit("refeição") { $0.toggleMeal(entry, on: day) }
        }
        // O que foi escrito à mão não volta com um toque em "Comi".
        if entry.eaten?.isOther == true {
            unmarking = Unmark(name: entry.optionName, action: change)
        } else {
            withAnimation(.spring(duration: 0.45), change)
        }
    }

    /// O prato do cartão voa até a faixa do dia. Sem foto na tela, não há o que voar.
    private func takeOff(_ entry: DayOverview.MealEntry) {
        guard !reduceMotion, let from = places.inCard[entry.id], let to = places.inStrip[entry.id], from.width > 0 else { return }
        landing = Landing(meal: entry.id, dish: entry.dish, from: from, to: to)
    }

    private func land(_ arrived: Landing) {
        guard landing == arrived else { return }
        withAnimation(.spring(duration: 0.35, bounce: 0.4)) { landing = nil }
    }

    /// Registra a refeição, passa para a próxima e deixa voltar atrás.
    private func settle(
        _ entry: DayOverview.MealEntry, _ action: String, on day: CalendarDay, _ body: (inout Diary) -> Void
    ) {
        withAnimation(.spring(duration: 0.45)) {
            edit(action, body)
            opened = nil
            let settled = model.diary.overview(of: day)?.meals.first { $0.id == entry.id }
            let isSkipped = settled?.isSkipped == true
            undo = MealUndo(
                text: "\(entry.meal.name): \(isSkipped ? "pulou" : "comeu")", meal: entry.id, day: day,
                vitamins: isSkipped ? [] : settled?.pendingVitamins ?? [])
        }
        if let undo { AccessibilityNotification.Announcement(undo.text).post() }
    }

    private func revert(_ undo: MealUndo) {
        withAnimation(.spring(duration: 0.45)) {
            self.undo = nil
            isOfferDue = false
            guard let entry = model.diary.overview(of: undo.day)?.meals.first(where: { $0.id == undo.meal }), entry.isSettled
            else { return }
            // As vitaminas marcadas na própria barra voltam junto.
            let taken = entry.vitamins.filter { dose in dose.isTaken && undo.vitamins.contains { $0.id == dose.id } }
            edit("desfez") { diary in
                diary.toggleMeal(entry, on: undo.day)
                for dose in taken { diary.toggleVitamin(dose, on: undo.day) }
            }
            opened = entry.id
        }
    }

    private func isTaken(_ undo: MealUndo) -> Bool {
        let pending = model.diary.overview(of: undo.day)?.pendingVitamins.map(\.id) ?? []
        return !undo.vitamins.contains { pending.contains($0.id) }
    }

    private func take(_ undo: MealUndo) {
        withAnimation(.snappy) {
            edit("vitamina") { $0.complete(meal: nil, vitamins: undo.vitamins.map(\.id), on: undo.day) }
        }
    }

    private struct UndoTimer: Equatable {
        let undo: UUID?
        let isPaused: Bool
    }

    /// Com uma folha aberta, o tempo não corre. Com o VoiceOver, chegar ao botão leva mais tempo.
    private func expireUndo() async {
        guard let undo, sheet == nil else { return }
        // Com vitaminas para marcar, há mais o que ler.
        let seconds = isVoiceOverOn ? 20 : undo.vitamins.isEmpty ? 5 : 8
        guard (try? await Task.sleep(for: .seconds(seconds))) != nil else { return }
        self.undo = nil
    }

    /// Só depois que a pessoa viu o prato pousar. Se ela já abriu outra coisa, fica para a próxima refeição.
    private func offerReminders() async {
        guard isOfferDue, (try? await Task.sleep(for: .seconds(2))) != nil else { return }
        isOfferDue = false
        guard sheet == nil, unmarking == nil, !isShowingCalories, model.diary.wantsReminders == nil else { return }
        (sheet, isOfferingReminders) = (.reminders, true)
    }

    /// Fechar a oferta sem responder é um "agora não": ela não volta a cada refeição. A chave continua no Cardápio.
    private func settleReminders() {
        guard isOfferingReminders else { return }
        isOfferingReminders = false
        if model.diary.wantsReminders == nil { model.edit("lembretes") { diary, _ in diary.setReminders(false) } }
    }
}
