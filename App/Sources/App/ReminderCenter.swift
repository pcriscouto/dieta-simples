import DietApplication
import DietDomain
import UserNotifications

/// Entrega os lembretes ao iOS e traz de volta as respostas dadas no próprio aviso.
@Observable
final class ReminderCenter: NSObject, UNUserNotificationCenterDelegate {
    /// Muda quando a pessoa abre o app por um aviso.
    private(set) var openings = 0
    @ObservationIgnored weak var model: AppModel?
    @ObservationIgnored private var wanted: [Reminder]?
    /// O que já está com o iOS, por identificador; `nil` até a primeira entrega desta abertura.
    @ObservationIgnored private var delivered: [Reminder.ID: Reminder]?
    @ObservationIgnored private var work: Task<Void, Never>?

    private var center: UNUserNotificationCenter { .current() }

    func start() {
        center.delegate = self
        center.setNotificationCategories(Set(Category.allCases.map(\.system)))
    }

    /// Pede a permissão. Responde `false` se ela foi negada, agora ou antes.
    func authorize() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Enquanto a pergunta do iOS não tem resposta, nada está bloqueado.
    func isBlocked() async -> Bool {
        await center.notificationSettings().authorizationStatus == .denied
    }

    /// Deixa agendados exatamente estes avisos, mexendo só nos que mudaram.
    func replace(with reminders: [Reminder]) {
        guard reminders != wanted else { return }
        wanted = reminders
        let previous = work
        work = Task {
            await previous?.value
            // Chegou uma lista mais nova enquanto esta esperava.
            guard wanted == reminders else { return }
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
                    // Sem permissão, por exemplo. A mesma lista, entregue de novo, tenta outra vez.
                    delivered?[reminder.id] = nil
                    if wanted == reminders { wanted = nil }
                }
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
        var date = DateComponents(calendar: Calendar(identifier: .gregorian))
        let parts = reminder.day.key.split(separator: "-").compactMap { Int($0) }
        (date.year, date.month, date.day) = (parts[0], parts[1], parts[2])
        (date.hour, date.minute) = (reminder.minutes / 60, reminder.minutes % 60)
        return UNNotificationRequest(
            identifier: reminder.id, content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: date, repeats: false))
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
            await answer(
                action, day: info["day"] as? String ?? "", meal: info["meal"] as? String ?? "",
                vitamins: info["vitamins"] as? [String] ?? [])
            done()
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler show: @escaping (UNNotificationPresentationOptions) -> Void
    ) { show([.banner, .sound]) }

    private func answer(_ action: String, day: String, meal: String, vitamins: [String]) async {
        switch Action(rawValue: action) {
        case .everything:
            model?.edit("aviso: tudo", dayKey: day) {
                $0.complete(meal: meal.isEmpty ? nil : meal, vitamins: vitamins, on: $1)
            }
        case .mealOnly: model?.edit("aviso: comeu", dayKey: day) { $0.complete(meal: meal, vitamins: [], on: $1) }
        case .skip: model?.edit("aviso: pulou", dayKey: day) { $0.skipMeal(meal, on: $1) }
        case nil: if action == UNNotificationDefaultActionIdentifier { openings += 1 }
        }
        // O iOS suspende o app quando esta função termina: antes, tudo precisa estar gravado e agendado.
        model?.flush()
        await work?.value
    }
}

private enum Action: String {
    case everything, mealOnly, skip

    func button(_ title: String) -> UNNotificationAction { UNNotificationAction(identifier: rawValue, title: title) }
}

private enum Category: String, CaseIterable {
    case meal, mealWithVitamins, vitamins

    init(_ reminder: Reminder) {
        self = reminder.meal == nil ? .vitamins : reminder.vitamins.isEmpty ? .meal : .mealWithVitamins
    }

    var system: UNNotificationCategory {
        let actions =
            switch self {
            case .meal: [Action.everything.button("Comi"), Action.skip.button("Pular")]
            case .mealWithVitamins:
                [Action.everything.button("Comi e tomei"), Action.mealOnly.button("Só comi"), Action.skip.button("Pular")]
            case .vitamins: [Action.everything.button("Tomei")]
            }
        return UNNotificationCategory(identifier: rawValue, actions: actions, intentIdentifiers: [])
    }
}
