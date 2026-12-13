import DietDomain
import DietStorage
import Foundation
import Observation

/// O estado do app: o diário, o dia de hoje e as ações que as telas chamam. Cada ação grava em disco.
@MainActor @Observable
public final class AppModel {
    /// Um problema de armazenamento que a pessoa precisa saber.
    public enum Notice: Equatable, Sendable {
        case cannotOpen, cannotSave, startedOver
    }

    public private(set) var diary = Diary()
    public private(set) var today: CalendarDay
    /// De segunda a domingo.
    public private(set) var week: [CalendarDay]
    public var notice: Notice?
    public let photos: PhotoLibrary

    @ObservationIgnored private var tomorrow: CalendarDay
    @ObservationIgnored private let file: DiaryFile
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private var isLoaded = false

    public init(folder: URL, now: @escaping () -> Date = { .now }) {
        self.now = now
        file = DiaryFile(folder: folder)
        photos = PhotoLibrary(folder: folder.appending(path: "fotos", directoryHint: .isDirectory))
        (today, tomorrow, week) = Self.days(around: now())
        load()
    }

    // MARK: Consultas

    public var diet: Diet? { diary.diet }
    public var todayOverview: DayOverview? { diary.overview(of: today) }
    public var tomorrowOverview: DayOverview? { diary.overview(of: tomorrow) }
    public var waterMl: Int { diary.waterMl(on: today) }

    // MARK: Ciclo de vida

    /// Ao abrir o app e na virada do dia.
    public func refresh() {
        let days = Self.days(around: now())
        if days.today != today { (today, tomorrow, week) = days }
        if !isLoaded { load() }
        downloadPhotos()
    }

    /// Repete o que falhou.
    public func retry() {
        if isLoaded { save() } else { load() }
    }

    private static func days(around date: Date) -> (today: CalendarDay, tomorrow: CalendarDay, week: [CalendarDay]) {
        let calendar = Calendar.current
        let next = calendar.date(byAdding: .day, value: 1, to: date)!
        return (
            CalendarDay(date, calendar: calendar), CalendarDay(next, calendar: calendar),
            CalendarDay.week(of: date, calendar: calendar)
        )
    }

    private func load() {
        do {
            switch try file.load() {
            case .diary(let saved): diary = saved
            case .damaged: notice = .startedOver
            }
            isLoaded = true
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
        do { try file.save(diary) } catch { notice = .cannotSave }
    }

    private func change(_ body: (inout Diary) -> Void) {
        body(&diary)
        save()
    }

    private func downloadPhotos() { photos.download(for: diet?.dishes ?? []) }

    // MARK: Hoje

    public func addWater(_ ml: Int) { change { $0.addWater(ml, on: today) } }
    public func toggle(_ meal: DayOverview.MealEntry) { change { $0.toggleMeal(meal, on: today) } }
    public func toggle(_ vitamin: DayOverview.VitaminEntry) { change { $0.toggleVitamin(vitamin.id, on: today) } }
    public func swapOption(of meal: DayOverview.MealEntry) { change { $0.swapOption(meal, on: today) } }
    public func usePlanToday(_ plan: DayPlan) { change { $0.usePlan(plan.id, onlyOn: today) } }

    // MARK: Toda semana

    public func assign(_ plan: DayPlan, to weekday: Weekday) {
        change { $0.assignPlan(plan.id, to: weekday, today: today) }
    }
    public func prefer(_ option: Int, for meal: Meal, in plan: DayPlan) {
        change { $0.prefer(option: option, meal: meal.id, plan: plan.id, today: today) }
    }
    public func addVitamin(name: String, dose: String, with type: MealType) {
        change { $0.addVitamin(name: name, dose: dose, with: type) }
    }
    public func remove(_ vitamin: Vitamin) { change { $0.removeVitamin(vitamin) } }

    public func use(_ diet: Diet) {
        change { $0.use(diet, today: today) }
        downloadPhotos()
    }
}
