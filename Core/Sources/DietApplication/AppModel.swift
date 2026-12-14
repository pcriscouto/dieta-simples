import DietDomain
import DietStorage
import Foundation
import Observation

/// O estado do app: o diário, o dia de hoje e as ações que as telas chamam. Cada ação aparece na hora e é gravada em
/// segundo plano.
@MainActor @Observable
public final class AppModel {
    /// Um problema de armazenamento que a pessoa precisa saber.
    public enum Notice: Equatable, Sendable {
        case cannotOpen, cannotSave, startedOver, recovered
    }

    public private(set) var diary = Diary()
    public private(set) var today: CalendarDay
    /// De segunda a domingo.
    public private(set) var week: [CalendarDay]
    public var notice: Notice?
    public let photos: PhotoLibrary

    /// Os últimos sete dias, com hoje no fim.
    public private(set) var recent: [CalendarDay]
    /// Minutos desde a meia-noite, na última vez que o app foi aberto ou usado.
    public private(set) var minutes: Int

    /// Hoje e os seis dias seguintes.
    @ObservationIgnored private var upcoming: [CalendarDay]
    @ObservationIgnored private let file: DiaryFile
    @ObservationIgnored private let writer: DiaryWriter
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let remind: @MainActor ([Reminder]) -> Void
    @ObservationIgnored private var isLoaded = false

    /// - Parameter remind: recebe a lista completa de avisos a cada mudança; a nova lista substitui a anterior.
    public init(
        folder: URL, now: @escaping () -> Date = { .now }, remind: @escaping @MainActor ([Reminder]) -> Void = { _ in }
    ) {
        self.now = now
        self.remind = remind
        file = DiaryFile(folder: folder)
        writer = DiaryWriter(file: file)
        photos = PhotoLibrary(folder: folder.appending(path: "fotos", directoryHint: .isDirectory))
        let clock = Clock(now())
        (today, week, recent, upcoming, minutes) = (clock.today, clock.week, clock.recent, clock.upcoming, clock.minutes)
        load()
    }

    // MARK: Consultas

    public var diet: Diet? { diary.diet }
    public var todayOverview: DayOverview? { diary.overview(of: today) }
    public var tomorrowOverview: DayOverview? { diary.overview(of: upcoming[1]) }

    /// A refeição da vez: pela hora, se for hoje; a primeira que falta, num dia que já passou.
    public func nextMeal(on day: CalendarDay) -> DayOverview.MealEntry? {
        diary.overview(of: day)?.nextMeal(at: day == today ? minutes : nil)
    }

    // MARK: Ciclo de vida

    /// Ao abrir o app e na virada do dia.
    public func refresh() {
        readClock()
        if !isLoaded { load() }
        downloadPhotos()
        updateReminders()
    }

    /// Repete o que falhou.
    public func retry() {
        if isLoaded { save() } else { refresh() }
    }

    private func readClock() {
        let clock = Clock(now())
        if clock.today != today { (today, week, recent, upcoming) = (clock.today, clock.week, clock.recent, clock.upcoming) }
        if clock.minutes != minutes { minutes = clock.minutes }
    }

    private func load() {
        do {
            switch try file.load() {
            case .diary(let saved): diary = saved
            case .damaged(_, let backup?):
                diary = backup
                notice = .recovered
            case .damaged: notice = .startedOver
            }
            isLoaded = true
            note("abriu")
        } catch {
            notice = .cannotOpen
        }
    }

    private func save() {
        // Sem ter lido o arquivo, gravar apagaria o que existe nele.
        guard isLoaded else {
            notice = .cannotOpen
            return
        }
        writer.save(diary) { [weak self] in
            Task { @MainActor in self?.notice = .cannotSave }
        }
    }

    /// Termina de gravar. Chame antes de o iOS suspender o app.
    public func flush() {
        if !writer.finish() { notice = .cannotSave }
    }

    private func change(_ action: String = #function, _ body: (inout Diary) -> Void) {
        body(&diary)
        save()
        note(action)
        readClock()
        updateReminders()
    }

    /// Uma mudança na dieta vale de hoje em diante, então o dia precisa estar certo antes dela.
    private func changeDiet(_ action: String = #function, _ body: (inout Diary) -> Void) {
        readClock()
        change(action, body)
    }

    private func note(_ action: String) {
        let log = diary.logs[today.key] ?? DayLog()
        let slots = { (marks: [DayLog.MealMark]) in marks.map(\.planned.slot.text).sorted() }
        writer.note(
            "\(now().formatted(.iso8601)) \(action) | \(today.key) comidas: \(slots(log.meals.filter { $0.eaten != nil })), puladas: \(slots(log.meals.filter { $0.eaten == nil })), tomadas: \(log.doses.map(\.slot.text).sorted()), água: \(log.waterMl)")
    }

    private func downloadPhotos() { photos.download(for: diet?.dishes ?? []) }

    private func updateReminders() {
        // Sem ter lido o diário, não dá para saber o que avisar.
        guard isLoaded else { return }
        let isOn = diary.wantsReminders == true
        remind(isOn ? Reminder.upcoming(in: diary, days: upcoming, now: minutes) : [])
    }

    // MARK: Um dia

    public func addWater(_ ml: Int, on day: CalendarDay) { change { $0.addWater(ml, on: day) } }
    public func toggle(_ meal: DayOverview.MealEntry, on day: CalendarDay) { change { $0.toggleMeal(meal, on: day) } }
    public func eat(_ other: MealOption, insteadOf meal: DayOverview.MealEntry, on day: CalendarDay) {
        change { $0.eat(other, insteadOf: meal, on: day) }
    }
    public func skip(_ meal: DayOverview.MealEntry, on day: CalendarDay) { change { $0.skipMeal(meal.id, on: day) } }
    public func toggle(_ vitamin: DayOverview.VitaminEntry, on day: CalendarDay) {
        change { $0.toggleVitamin(vitamin, on: day) }
    }
    public func swapOption(of meal: DayOverview.MealEntry, on day: CalendarDay) {
        change { $0.swapOption(meal, on: day) }
    }
    public func usePlan(_ plan: DayPlan, onlyOn day: CalendarDay) { change { $0.usePlan(plan.id, onlyOn: day) } }
    public func take(_ group: DayOverview.VitaminGroup, on day: CalendarDay) {
        change { $0.complete(meal: nil, vitamins: group.entries.map(\.id), on: day) }
    }

    // MARK: Lembretes

    public func setReminders(_ isOn: Bool) { change { $0.setReminders(isOn) } }

    /// Resposta dada no próprio aviso, às vezes depois da meia-noite: vale para o dia do aviso.
    public func complete(meal: String?, vitamins: [String], dayKey: String) {
        answer(dayKey) { $0.complete(meal: meal, vitamins: vitamins, on: $1) }
    }
    public func skip(meal: String, dayKey: String) { answer(dayKey) { $0.skipMeal(meal, on: $1) } }

    private func answer(_ dayKey: String, action: String = #function, _ body: (inout Diary, CalendarDay) -> Void) {
        readClock()
        guard let day = recent.first(where: { $0.key == dayKey }) else { return }
        change(action) { body(&$0, day) }
    }

    // MARK: Toda semana

    public func assign(_ plan: DayPlan, to weekday: Weekday) {
        changeDiet { $0.assignPlan(plan.id, to: weekday, today: today) }
    }
    public func prefer(_ option: Int, for meal: Meal, in plan: DayPlan) {
        changeDiet { $0.prefer(option: option, meal: meal.id, plan: plan.id, today: today) }
    }
    public func save(_ meal: Meal, in plan: DayPlan.ID) { changeDiet { $0.save(meal, in: plan, today: today) } }
    public func remove(_ meal: Meal.ID, from plan: DayPlan.ID) { changeDiet { $0.remove(meal, from: plan, today: today) } }
    public func addVitamin(name: String, dose: String, with type: MealType) {
        changeDiet { $0.addVitamin(name: name, dose: dose, with: type, today: today) }
    }
    public func remove(_ vitamin: Vitamin) { changeDiet { $0.removeVitamin(vitamin, today: today) } }

    public func use(_ diet: Diet) {
        changeDiet { $0.use(diet, today: today) }
        downloadPhotos()
    }
}

/// O que o app precisa saber da data e da hora.
private struct Clock {
    let today: CalendarDay
    let week: [CalendarDay]
    let recent: [CalendarDay]
    let upcoming: [CalendarDay]
    let minutes: Int

    /// Sempre o calendário gregoriano: a chave do registro não pode mudar com um ajuste do iPhone.
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar
    }

    init(_ date: Date, calendar: Calendar = Self.calendar) {
        today = CalendarDay(date, calendar: calendar)
        week = CalendarDay.week(of: date, calendar: calendar)
        recent = CalendarDay.days(-6...0, from: date, calendar: calendar)
        upcoming = CalendarDay.days(0...6, from: date, calendar: calendar)
        let time = calendar.dateComponents([.hour, .minute], from: date)
        minutes = time.hour! * 60 + time.minute!
    }
}
