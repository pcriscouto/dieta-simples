import Accessibility
import ChatGPT
import DietApplication
import DietDomain
import DietExchange
import SwiftUI

struct TodayView: View {
    @Environment(\.askChatGPT) private var askChatGPT
    @Environment(\.chooseIdeas) private var chooseIdeas
    @Environment(AppModel.self) private var model
    @Environment(ChatGPTSession.self) private var chatGPT
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Muda quando a pessoa toca na aba já aberta.
    let returns: Int
    /// Dia aberto para corrigir; sem ele, hoje.
    @State private var picked: CalendarDay?
    /// Cartão aberto pelo toque ou pelo gesto; sem ele, o da refeição da vez.
    @State private var opened: DayStop.ID?
    /// A hora de agora, de minuto em minuto: o "+" anda com ela.
    @State private var clock: Int?
    /// A hora escolhida para o que vai ser registrado fora do plano; sem ela, agora.
    @State private var addingAt: Int?
    /// A conta do que está sendo registrado fora do plano.
    @State private var calculator = DishCalculator()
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
    /// As calorias do prato que pousou, voando até o anel.
    @State private var grains: Grains?
    /// O que o anel mostrava antes de marcar, até as calorias chegarem.
    @State private var heldKcal: Int?
    @State private var arrivals = 0
    /// Os pratos do dia voando da faixa até o fim do dia, quando ele fecha na frente da pessoa.
    @State private var endingFlights: [Landing] = []
    /// O lugar deles no fim do dia espera vazio.
    @State private var arriving: Set<DayOverview.MealEntry.ID> = []
    /// O verde do dia completo espera os pratos chegarem.
    @State private var holdsGreen = false
    /// Altura visível acima da água. O cartão da refeição ocupa o que sobra dela; se não couber, a tela rola.
    @State private var height = 600.0
    /// Num iPhone baixo, como o SE, tudo encolhe um pouco para os botões caberem sem rolar.
    private var isCompact: Bool { height < 500 }

    private enum Sheet: Identifiable {
        case day, history, water, reminders
        case change(DayOverview.MealEntry)
        case other(DayOverview.MealEntry)
        /// Uma comida fora do plano: escrever, fotografar ou corrigir.
        case write
        case adjust(Extra)

        var id: String {
            switch self {
            case .day: "day"
            case .history: "history"
            case .water: "water"
            case .reminders: "reminders"
            case .change(let entry): "change-\(entry.id)"
            case .other(let entry): "other-\(entry.id)"
            case .write: "write"
            case .adjust(let extra): extra.key
            }
        }
    }

    var body: some View {
        let state = model.todayState(on: picked, now: clock, opened: opened, adding: addingAt)
        VStack(spacing: 10) {
            ScrollView {
                VStack(spacing: 10) {
                    header(state)
                    if !state.isToday {
                        HStack(spacing: 10) {
                            backToToday
                            if state.canFollowPlan { followPlan(on: state.day) }
                        }
                    }
                    if let overview = state.overview {
                        DayStrip(
                            stops: state.stops, selection: state.focus?.id, forgotten: state.forgotten, maxSize: isCompact ? 50 : 62, places: places,
                            landing: landing?.meal, onOpen: { stop in withAnimation(.spring(duration: 0.4)) { opened = stop.id } },
                            actions: stripActions(state))
                        // Outro dia, outra fila: ela volta para o fim.
                        .id(state.day)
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
        }
        .padding(.top, 4)
        .padding(.bottom, 8)
        // Atrás das calorias, a tela sai de foco.
        .blur(radius: isShowingCalories ? 10 : 0)
        .accessibilityHidden(isShowingCalories)
        .overlay { flights }
        .coordinateSpace(.named(PlatePlaces.space))
        .overlay(alignment: .top) { if let overview = state.overview { calories(overview) } }
        .confirmUnmark($unmarking)
        .sheet(item: $sheet, onDismiss: settleReminders) { content(of: $0, state) }
        .onChange(of: model.today) {
            (picked, opened, sheet, undo, isShowingCalories) = (nil, nil, nil, nil, false)
            (grains, heldKcal) = (nil, nil)
            settleEnding()
            stopAdding()
        }
        .onChange(of: model.minutes) { clock = model.minutes }
        // Sair do cartão do "+" sem nada em andamento devolve a hora para agora.
        .onChange(of: opened) { if opened != DayStop.Adding.id, calculator.request == nil, calculator.estimate == nil { stopAdding() } }
        .task { await followClock() }
        .onChange(of: returns) {
            showCalories(false)
            pick(model.today)
        }
        // Voltar de outra aba é voltar para hoje.
        .onDisappear {
            (picked, opened, undo, landing, isShowingCalories, isOfferDue) = (nil, nil, nil, nil, false, false)
            (grains, heldKcal) = (nil, nil)
            settleEnding()
            stopAdding()
        }
        // O dia acabou de fechar, na frente da pessoa: não ao abrir o app nem ao trocar de dia.
        .onChange(of: EndingKey(day: state.day, isOpen: state.ending != nil), endingChanged)
        .task(id: UndoTimer(undo: undo?.id, isPaused: sheet != nil)) { await expireUndo() }
        .task(id: isOfferDue) { await offerReminders() }
        // Se o voo for interrompido, o anel não fica parado no número antigo.
        .task(id: heldKcal) { await releaseRing() }
        // Só ao marcar: trocar de dia também muda a conta, mas não é uma conquista.
        .sensoryFeedback(trigger: Mark(day: state.day, count: state.overview.map { $0.eatenCount + $0.extras.count } ?? 0)) { old, new in
            old.day == new.day && new.count > old.count ? .success : nil
        }
    }

    /// O que voa por cima da tela: o prato marcado, as calorias dele e os pratos que vão para o fim do dia.
    private var flights: some View {
        ZStack {
            if let landing { LandingPlate(landing: landing, places: places) { land(landing) }.id(landing.id) }
            if let grains { CalorieGrains(grains: grains) { arrive(grains) }.id(grains.id) }
            ForEach(endingFlights) { flight in LandingPlate(landing: flight, places: places) { reachEnding(flight) } }
        }
    }

    private func endingChanged(_ old: EndingKey, _ new: EndingKey) {
        guard old.day == new.day, !old.isOpen, new.isOpen else { return settleEnding() }
        closeDay(new.day)
    }

    private struct EndingKey: Equatable {
        let day: CalendarDay
        let isOpen: Bool
    }

    private struct Mark: Equatable {
        let day: CalendarDay
        let count: Int
    }

    // MARK: Partes

    private func header(_ state: TodayState) -> some View {
        TodayHeader(
            title: state.title, shortTitle: state.shortTitle, name: dayName(state), date: longDate(state.day), dayKey: state.day.key,
            water: (state.waterMl, state.waterGoalMl), onDrink: { drink($0, on: state.day) }, onWater: { sheet = .water },
            day: state.overview, plans: state.plans, isHidden: isShowingCalories
        ) {
            sheet = .history
        } onPlan: {
            sheet = .day
        } onCalories: {
            showCalories(true)
        }
            .covered(undo != nil, heldKcal: heldKcal, arrivals: arrivals, places: places)
            .overlay {
                if let undo {
                    // O anel fica à vista ao lado da barra: é nele que as calorias do prato chegam.
                    UndoBar(undo: undo, isTaken: isTaken(undo)) { take(undo) } onUndo: { revert(undo) } onDismiss: { self.undo = nil }
                        .padding(.trailing, state.overview == nil ? 0 : 56)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: undo)
    }

    private func dayName(_ state: TodayState) -> String {
        if state.isToday { return "Hoje" }
        if model.today.adding(days: -1) == state.day { return "Ontem" }
        return state.day.weekday.name
    }

    private func longDate(_ day: CalendarDay) -> String {
        "\(day.weekday.name.lowercased()), \(day.number) de \(day.monthName.lowercased())"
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

    /// Um dia sem nenhuma marca: num toque, foi como o plano.
    private func followPlan(on day: CalendarDay) -> some View {
        // A pílula vira o ✓ e só então o dia se marca.
        MorphingPill(kind: .filled, height: 44) {
            withAnimation(.spring(duration: 0.45)) {
                var followed: Diary.Followed?
                model.edit("seguiu o plano") { diary, _ in followed = diary.followPlan(on: day) }
                if let followed, !followed.isEmpty {
                    undo = MealUndo(text: "Dia marcado como o plano", action: .followed(followed), day: day)
                }
            }
            if let undo { AccessibilityNotification.Announcement(undo.text).post() }
        } label: {
            Label("Segui o plano", systemImage: "checkmark").font(.subheadline.weight(.semibold))
        }
    }

    private func pager(_ state: TodayState, _ overview: DayOverview) -> some View {
        // Voltar para a refeição da vez é como não ter aberto nenhuma: ela continua seguindo a hora.
        let selection = Binding { state.focus?.id } set: { opened = $0 == state.turn?.id ? nil : $0 }
        return MealPager(stops: state.stops, selection: selection, hasEnding: state.ending != nil) { stop in
            card(stop, state)
        } ending: {
            if let ending = state.ending {
                EndingCard(
                    ending: ending, day: overview, balance: DayBalance(model.diary.record(of: state.day)), repeated: state.repeatedDoses,
                    places: places, arriving: arriving, holdsGreen: holdsGreen
                ) { vitamin in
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

    @ViewBuilder private func card(_ stop: DayStop, _ state: TodayState) -> some View {
        switch stop {
        case .meal(let entry):
            // Num dia que passou, toda refeição sem marca ficou para trás.
            card(entry, extras: extraActions(state), isForgotten: state.forgotten.contains(entry.id) || !state.isToday, on: state.day,
                 timing: timing(of: entry, turn: state.turn, on: state.day),
                 goals: state.overview.map { DayGoals(kcal: $0.kcalGoal, macros: $0.macroGoals) })
        case .snack(let snack): SnackCard(snack: snack, isCompact: isCompact, actions: extraActions(state))
        case .adding(let adding):
            AddingCard(
                adding: adding, known: model.diary.usualExtras(on: state.day), canTalk: chatGPT.isConnected, isCompact: isCompact,
                isOpen: state.focus?.id == stop.id, calculator: calculator, onAsk: calculate, onTime: { setTime($0, state) },
                onWrite: { sheet = .write }, onEat: { add($0, state) })
        }
    }

    /// A refeição da vez: "Agora" perto da hora dela, "A seguir" antes.
    private func timing(of entry: DayOverview.MealEntry, turn: DayOverview.MealEntry?, on day: CalendarDay) -> String? {
        let now = clock ?? model.currentMinutes
        guard day == model.today, !entry.isSettled, turn?.id == entry.id else { return nil }
        return abs(now - entry.meal.minutes) <= 45 ? "Agora" : now < entry.meal.minutes ? "A seguir" : nil
    }

    /// Só hoje e antes de marcar: depois de comido, não há o que trocar.
    private func ideas(for entry: DayOverview.MealEntry, on day: CalendarDay) -> (() -> Void)? {
        guard let askChatGPT, day == model.today, !entry.isSettled else { return nil }
        let request = "Três ideias para \(entry.meal.name.lowercasedFirst.withArticle) de hoje, no lugar de \(entry.optionName.lowercasedFirst)"
        // No almoço e no jantar, a proteína vem antes: nada de prato com o que a pessoa não tem em casa.
        if let chooseIdeas, ProteinChoice.asks(about: entry.meal), let diet = model.diet {
            let proteins = ProteinChoice.families(for: entry.meal, in: diet)
            if !proteins.isEmpty { return { chooseIdeas(request, proteins) } }
        }
        return { askChatGPT(request) }
    }

    private func card(
        _ entry: DayOverview.MealEntry, extras: ExtraActions, isForgotten: Bool, on day: CalendarDay, timing: String?, goals: DayGoals?
    ) -> some View {
        MealCard(
            entry: entry, isCompact: isCompact, places: places, isLanding: landing?.meal == entry.id, extras: extras,
            isForgotten: isForgotten, onToggle: { toggle(entry, on: day) },
            onChange: { sheet = .change(entry) }, onSkip: { skip(entry, on: day) },
            onChoose: { option in edit("trocou o prato") { $0.choose(option: option, for: entry, on: day) } },
            timing: timing,
            onIdeas: ideas(for: entry, on: day),
            goals: goals,
            onPortion: { portion in edit("porção") { $0.setPortion(portion, for: entry, on: day) } },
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
        .background(Color.card, in: .rect(cornerRadius: 32))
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
                settle(entry, "comeu outra coisa", on: day) { $0.eat(dish, insteadOf: entry, on: day, at: model.time(on: day)) }
            }
        case .write:
            if let adding = state.adding {
                OtherMealView(adding: adding, calculator: calculator) { setTime($0, state) } onEat: { add($0, state) }
            }
        case .adjust(let extra):
            AdjustExtraView(extra: extra) { new in edit("ajustou a mais") { $0.save(new, on: day) } }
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
            takeOff(entry, on: day)
            settle(entry, "refeição", on: day) { $0.toggleMeal(entry, on: day, at: model.time(on: day)) }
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

    private func stripActions(_ state: TodayState) -> StripActions {
        StripActions { toggle($0, on: state.day) } onSkip: { skip($0, on: state.day) } onChange: { sheet = .change($0) } onUnmark: {
            toggle($0, on: state.day)
        }
    }

    private func skip(_ entry: DayOverview.MealEntry, on day: CalendarDay) {
        settle(entry, "pulou", on: day) { $0.skipMeal(entry.id, on: day) }
    }

    // MARK: Fora do plano

    private func extraActions(_ state: TodayState) -> ExtraActions {
        ExtraActions(latest: state.adding?.latest ?? 24 * 60 - 1) { new in
            withAnimation(.spring(duration: 0.45)) {
                // O cartão segue a comida, mesmo que a hora nova a leve para outra refeição.
                let hasMoved = state.overview?.extras.first { $0.id == new.id }?.minutes != new.minutes
                edit("ajustou a mais") { $0.save(new, on: state.day) }
                if hasMoved { opened = new.key }
            }
        } onAdjust: {
            sheet = .adjust($0)
        } onRemove: { extra in
            withAnimation(.spring(duration: 0.45)) {
                edit("tirou a mais") { $0.remove(extra, on: state.day) }
                // O cartão fica aberto, a menos que não tenha sobrado nada nele.
                switch state.focus {
                case .meal(let entry): opened = entry.id
                case .snack(let snack): opened = snack.foods.first { $0 != extra }?.key
                case .adding, nil: break
                }
                undo = MealUndo(text: "Tirou: \(extra.dish.name.lowercasedFirst)", action: .removed(extra), day: state.day)
            }
            if let undo { AccessibilityNotification.Announcement(undo.text).post() }
        }
    }

    private func setTime(_ minutes: Int, _ state: TodayState) {
        withAnimation(.spring(duration: 0.45)) { addingAt = state.isToday && minutes == state.adding?.latest ? nil : minutes }
    }

    private func calculate(_ heard: String) {
        let foods = FoodCatalog.foods(of: model.diet, created: model.diary.createdFoods)
        calculator.ask(heard, isSpoken: true, foods: foods, settles: false, with: chatGPT)
    }

    /// Registra na hora escolhida e mostra onde a comida foi parar: no lugar dela ou dentro de uma refeição.
    private func add(_ dish: MealOption, _ state: TodayState) {
        guard let adding = state.adding else { return }
        let extra = Extra(dish, at: adding.minutes)
        withAnimation(.spring(duration: 0.45)) {
            edit("comeu a mais") { $0.save(extra, on: state.day) }
            opened = extra.key
            stopAdding()
            undo = MealUndo(text: "Comeu: \(dish.name.lowercasedFirst)", action: .added(extra), day: state.day)
        }
        if let undo { AccessibilityNotification.Announcement(undo.text).post() }
    }

    private func stopAdding() {
        addingAt = nil
        calculator.forget()
    }

    private func followClock() async {
        while !Task.isCancelled {
            if clock != model.currentMinutes { withAnimation(.spring(duration: 0.45)) { clock = model.currentMinutes } }
            let second = Calendar.current.component(.second, from: .now)
            guard (try? await Task.sleep(for: .seconds(60 - second))) != nil else { return }
        }
    }

    // MARK: Marcar e desfazer

    /// O prato do cartão voa até a faixa do dia. Sem foto na tela, não há o que voar.
    private func takeOff(_ entry: DayOverview.MealEntry, on day: CalendarDay) {
        guard !reduceMotion, let from = places.inCard[entry.id], let to = places.inStrip[entry.id], from.width > 0 else { return }
        landing = Landing(meal: entry.id, dish: entry.dish, from: from, to: to)
        // O anel espera as calorias: guarda o número de antes, e não o de um voo que ainda não chegou.
        if places.ring != nil, heldKcal == nil { heldKcal = model.diary.overview(of: day)?.kcalEaten }
    }

    private func land(_ arrived: Landing) {
        guard landing == arrived else { return }
        withAnimation(.spring(duration: 0.35, bounce: 0.4)) { landing = nil }
        if heldKcal != nil, let ring = places.ring { grains = Grains(from: arrived.target(in: places), to: ring) }
    }

    /// Os pratos do dia saem da faixa e pousam no fim do dia, um depois do outro, o maior por último; o verde espera por eles.
    private func closeDay(_ day: CalendarDay) {
        guard !reduceMotion, let overview = model.diary.overview(of: day) else { return }
        let eaten = overview.meals.filter(\.isEaten)
        arriving = Set(eaten.map(\.id))
        holdsGreen = overview.isComplete
        Task {
            // Espera o último prato pousar na faixa e o fim do dia ocupar a tela.
            guard (try? await Task.sleep(for: .milliseconds(650))) != nil, !arriving.isEmpty else { return }
            let flights = eaten
                .compactMap { entry -> Landing? in
                    guard let from = places.inStrip[entry.id], let to = places.inEnding[entry.id] else { return nil }
                    return Landing(meal: entry.id, dish: entry.dish, from: from, to: to, destination: .ending)
                }
                .sorted { $0.to.width < $1.to.width }
            guard !flights.isEmpty else { return settleEnding() }
            endingFlights = flights.enumerated().map { index, flight in
                var flight = flight
                flight.delay = Double(index) * 0.14
                return flight
            }
        }
    }

    private func reachEnding(_ flight: Landing) {
        arriving.remove(flight.meal)
        endingFlights.removeAll { $0.id == flight.id }
        if endingFlights.isEmpty { settleEnding() }
    }

    /// Tudo no lugar: os pratos à vista e o verde livre para se espalhar.
    private func settleEnding() {
        (endingFlights, arriving, holdsGreen) = ([], [], false)
    }

    /// O último grão entrou: o anel anda e dá um pulo.
    private func arrive(_ arrived: Grains) {
        guard grains == arrived else { return }
        grains = nil
        arrivals += 1
        withAnimation(.spring(duration: 0.8)) { heldKcal = nil }
    }

    private func releaseRing() async {
        guard heldKcal != nil, (try? await Task.sleep(for: .seconds(2.5))) != nil else { return }
        grains = nil
        withAnimation(.spring(duration: 0.8)) { heldKcal = nil }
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
                text: "\(entry.meal.name): \(isSkipped ? "pulou" : "comeu")", action: .settled(entry.id), day: day,
                vitamins: isSkipped ? [] : settled?.pendingVitamins ?? [])
        }
        if let undo { AccessibilityNotification.Announcement(undo.text).post() }
    }

    private func revert(_ undo: MealUndo) {
        withAnimation(.spring(duration: 0.45)) {
            self.undo = nil
            isOfferDue = false
            guard case .settled(let meal) = undo.action else { return revertExtra(undo) }
            guard let entry = model.diary.overview(of: undo.day)?.meals.first(where: { $0.id == meal }), entry.isSettled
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

    private func revertExtra(_ undo: MealUndo) {
        switch undo.action {
        case .settled: break
        case .added(let extra):
            edit("desfez") { $0.remove(extra, on: undo.day) }
            opened = nil
        case .removed(let extra):
            edit("desfez") { $0.save(extra, on: undo.day) }
            opened = extra.key
        case .followed(let followed):
            edit("desfez") { $0.unfollow(followed, on: undo.day) }
            opened = nil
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

    /// Fechar a oferta sem responder é um "agora não": ela não volta a cada refeição. A chave continua no Plano.
    private func settleReminders() {
        guard isOfferingReminders else { return }
        isOfferingReminders = false
        if model.diary.wantsReminders == nil { model.edit("lembretes") { diary, _ in diary.setReminders(false) } }
    }
}
