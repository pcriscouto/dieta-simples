import ActivityKit
import DietApplication
import DietDomain
import UserNotifications

/// Entrega os lembretes ao iOS, como avisos ou Atividades ao Vivo (`LiveReminders`), e traz de volta as respostas dadas neles.
@Observable
final class ReminderCenter: NSObject, UNUserNotificationCenterDelegate {
    /// Muda quando a pessoa abre o app por um aviso.
    private(set) var openings = 0
    @ObservationIgnored weak var model: AppModel?
    @ObservationIgnored private var wanted: Plan?
    /// O que já está com o iOS, por identificador; `nil` até a primeira entrega desta abertura.
    @ObservationIgnored private var delivered: [Reminder.ID: Reminder]?
    @ObservationIgnored private var work: Task<Void, Never>?

    private struct Plan: Equatable {
        let upcoming: [Reminder]
        let today: [Reminder]
        let isLive: Bool
    }

    private var center: UNUserNotificationCenter { .current() }

    func start() {
        center.delegate = self
        center.setNotificationCategories(Set(Category.allCases.map(\.system)))
        AnswerReminder.respond = { [weak self] id, answer in await self?.answerLive(answer, to: id) }
    }

    /// Pede a permissão. Responde `false` se ela foi negada, agora ou antes.
    func authorize() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Enquanto a pergunta do iOS não tem resposta, nada está bloqueado.
    func isBlocked() async -> Bool {
        await center.notificationSettings().authorizationStatus == .denied
    }

    /// Deixa agendado exatamente o que o diário pede, mexendo só no que mudou.
    func follow(_ change: Change) {
        let plan = Plan(
            upcoming: change.reminders, today: change.remindersOfToday, isLive: change.diary.reminderSettings.style == .live)
        // Ao vivo, voltar ao app sempre completa o que antes não coube.
        guard plan != wanted || plan.isLive && change.cause == .refreshed else { return }
        wanted = plan
        let previous = work
        work = Task {
            await previous?.value
            // Chegou um pedido mais novo enquanto este esperava.
            guard wanted == plan, let photos = model?.photos else { return }
            let live = await LiveReminders.replace(
                with: plan.isLive ? plan.upcoming : [], today: plan.isLive ? plan.today : [], photos: photos)
            await notify(plan.upcoming.filter { !live.contains($0.id) })
        }
    }

    private func notify(_ reminders: [Reminder]) async {
        let new = Dictionary(uniqueKeysWithValues: reminders.map { ($0.id, $0) })
        if let delivered {
            center.removePendingNotificationRequests(withIdentifiers: delivered.keys.filter { new[$0] == nil })
        } else {
            center.removeAllPendingNotificationRequests()
        }
        let old = delivered ?? [:]
        delivered = new
        for reminder in reminders where old[reminder.id] != reminder {
            do {
                try await center.add(request(for: reminder))
            } catch {
                // Sem permissão, por exemplo. O mesmo pedido, feito de novo, tenta outra vez.
                delivered?[reminder.id] = nil
                wanted = nil
            }
        }
    }

    func clearDelivered() { center.removeAllDeliveredNotifications() }

    private func request(for reminder: Reminder) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        content.body = reminder.body
        content.sound = .default
        content.categoryIdentifier = Category(reminder).rawValue
        content.userInfo = ["day": reminder.day.key, "meal": reminder.meal ?? "", "vitamins": reminder.vitamins]
        return UNNotificationRequest(
            identifier: reminder.id, content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: reminder.dateComponents, repeats: false))
    }

    // MARK: Respostas

    // Com closures, e não `async`: o iOS exige que elas sejam chamadas na thread principal.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler done: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        let action = response.actionIdentifier
        Task {
            if action == UNNotificationDefaultActionIdentifier { openToday() }
            await answer(
                ReminderAnswer(rawValue: action), day: info["day"] as? String ?? "", meal: info["meal"] as? String ?? "",
                vitamins: info["vitamins"] as? [String] ?? [])
            done()
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler show: @escaping (UNNotificationPresentationOptions) -> Void
    ) { show([.banner, .sound]) }

    /// Um lembrete foi tocado.
    func openToday() { openings += 1 }

    private func answerLive(_ answer: ReminderAnswer, to id: String) async {
        guard let reminder = Activity<ReminderActivity>.activities.first(where: { $0.attributes.id == id })?.attributes else { return }
        // Antes de mudar o diário, que tiraria da tela sem mostrar a resposta.
        await LiveReminders.close(id, answer: answer == .skip ? "Refeição pulada" : "Marcado")
        await self.answer(answer, day: reminder.day, meal: reminder.meal, vitamins: reminder.vitamins)
    }

    private func answer(_ answer: ReminderAnswer?, day: String, meal: String, vitamins: [String]) async {
        switch answer {
        case .everything:
            model?.edit("lembrete: tudo", dayKey: day) { [model] in
                $0.complete(meal: meal.isEmpty ? nil : meal, vitamins: vitamins, on: $1, at: model?.time(on: $1))
            }
        case .mealOnly:
            model?.edit("lembrete: comeu", dayKey: day) { [model] in $0.complete(meal: meal, vitamins: [], on: $1, at: model?.time(on: $1)) }
        case .skip: model?.edit("lembrete: pulou", dayKey: day) { $0.skipMeal(meal, on: $1) }
        case nil: break
        }
        // O iOS suspende o app quando esta função termina: antes, tudo precisa estar gravado e agendado.
        model?.flush()
        await work?.value
    }
}

extension ReminderAnswer {
    fileprivate func button(_ title: String) -> UNNotificationAction { UNNotificationAction(identifier: rawValue, title: title) }
}

private enum Category: String, CaseIterable {
    case meal, mealWithVitamins, vitamins

    init(_ reminder: Reminder) {
        self = reminder.meal == nil ? .vitamins : reminder.vitamins.isEmpty ? .meal : .mealWithVitamins
    }

    var system: UNNotificationCategory {
        let actions =
            switch self {
            case .meal: [ReminderAnswer.everything.button("Comi"), ReminderAnswer.skip.button("Pular")]
            case .mealWithVitamins:
                [ReminderAnswer.everything.button("Comi e tomei"), ReminderAnswer.mealOnly.button("Só comi"), ReminderAnswer.skip.button("Pular")]
            case .vitamins: [ReminderAnswer.everything.button("Tomei")]
            }
        return UNNotificationCategory(identifier: rawValue, actions: actions, intentIdentifiers: [])
    }
}
