import DietDomain
import DietStorage
import Foundation
import Observation

/// O estado do app: o diário e o dia de hoje. As telas mudam o diário com `edit`; as regras de cada mudança são do `Diary`.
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
    @ObservationIgnored private var effects: [@MainActor (Change) -> Void] = []
    @ObservationIgnored private var isLoaded = false
    @ObservationIgnored private let products: ProductBase
    @ObservationIgnored private let complete: (inout Diary) -> Void

    /// - Parameters:
    ///   - fetchProduct: troca a internet nos testes.
    ///   - complete: preenche, ao abrir, o que um arquivo antigo não guardava. Só é gravado junto com a próxima mudança.
    public init(
        folder: URL, now: @escaping () -> Date = { .now }, fetchProduct: ProductBase.Fetch? = nil,
        complete: @escaping (inout Diary) -> Void = { _ in }
    ) {
        self.complete = complete
        self.now = now
        products = fetchProduct.map(ProductBase.init) ?? ProductBase()
        file = DiaryFile(folder: folder)
        writer = DiaryWriter(file: file)
        photos = PhotoLibrary(folder: folder.appending(path: "fotos", directoryHint: .isDirectory))
        let clock = Clock(now())
        (today, week, recent, upcoming, minutes) = (clock.today, clock.week, clock.recent, clock.upcoming, clock.minutes)
        observe { [writer] in if let note = $0.note { writer.note(note) } }
        observe { [photos] in photos.follow($0) }
        load()
    }

    // MARK: Consultas

    public var diet: Diet? { diary.diet }
    public var todayOverview: DayOverview? { diary.overview(of: today) }

    /// - Parameters:
    ///   - day: hoje, se nenhum for dado.
    ///   - now: a hora de agora.
    ///   - opened: o lugar da faixa do dia aberto pelo toque.
    ///   - adding: a hora escolhida para a comida fora do plano.
    public func todayState(on day: CalendarDay?, now: Int? = nil, opened: DayStop.ID?, adding: Int? = nil) -> TodayState {
        TodayState(
            diary, day: day ?? today, today: today, tomorrow: upcoming[1], minutes: minutes, now: now, opened: opened, adding: adding)
    }

    /// Quantos minutos desde a meia-noite, agora. Não muda nada na tela: quem precisa acompanhar o relógio pergunta de novo.
    public var currentMinutes: Int { Clock(now()).minutes }

    /// A hora de agora, se o dia é hoje: a de uma refeição marcada neste momento.
    public func time(on day: CalendarDay) -> Int? {
        let clock = Clock(now())
        return clock.today == day ? clock.minutes : nil
    }

    /// O que se sabe de um código de barras, para conferir antes de adicionar. O que a pessoa já conferiu vem primeiro.
    public func foodForm(for code: Barcode) async -> FoodForm {
        if let known = diary.createdFood(code) { return FoodForm(known, code: code) }
        do {
            return FoodForm(try await products.product(code), code: code)
        } catch {
            return FoodForm(offline: code)
        }
    }

    /// Os últimos dias, com hoje no fim.
    public func lastDays(_ count: Int) -> [CalendarDay] {
        CalendarDay.days(1 - count...0, from: now(), calendar: Clock.calendar)
    }

    // MARK: Ciclo de vida

    /// Ao abrir o app e na virada do dia.
    public func refresh() {
        readClock()
        if !isLoaded { load() }
        announce(.refreshed)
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
            complete(&diary)
            isLoaded = true
            announce(.opened)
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

    // MARK: Mudanças

    /// Toda mudança no diário passa por aqui: aparece na hora, é gravada em segundo plano e chega aos efeitos.
    ///
    /// - Parameters:
    ///   - action: como aparece no histórico de atividade.
    ///   - body: recebe também o dia de hoje, já conferido: uma mudança na dieta vale dele em diante.
    public func edit(_ action: String, _ body: (inout Diary, _ today: CalendarDay) -> Void) {
        readClock()
        let before = diary.diet
        body(&diary, today)
        save()
        announce(.edited(action), changedDiet: diary.diet != before)
    }

    /// Resposta dada no próprio aviso, às vezes depois da meia-noite: vale para o dia do aviso.
    public func edit(_ action: String, dayKey: String, _ body: (inout Diary, _ day: CalendarDay) -> Void) {
        readClock()
        guard let day = recent.first(where: { $0.key == dayKey }) else { return }
        edit(action) { diary, _ in body(&diary, day) }
    }

    /// O que está marcado no dia (hoje, se nenhum for dado) e deixaria de aparecer com a mudança, que não acontece.
    public func preview(on day: CalendarDay? = nil, _ body: (inout Diary, _ today: CalendarDay) -> Void) -> [String] {
        diary.marksLost(on: day ?? today) { body(&$0, today) }
    }

    // MARK: Efeitos

    /// Inscreve algo que acontece fora do diário quando ele muda: avisos, fotos, um widget.
    ///
    /// Roda depois de cada mudança, ao abrir o app e na virada do dia, na ordem de inscrição. Nunca roda sem o diário ter
    /// sido lido.
    public func observe(_ effect: @escaping @MainActor (Change) -> Void) { effects.append(effect) }

    private func announce(_ cause: Change.Cause, changedDiet: Bool = false) {
        guard isLoaded else { return }
        let change = Change(
            cause: cause, diary: diary, changedDiet: changedDiet, date: now(), today: today, upcoming: upcoming, minutes: minutes)
        for effect in effects { effect(change) }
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
    static var calendar: Calendar {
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
