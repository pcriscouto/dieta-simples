import ActivityKit
import DietApplication
import DietDomain
import UIKit

/// Entrega os lembretes como Atividades ao Vivo, agendadas no próprio iPhone.
///
/// O iOS só aceita agendar com o app aberto (num botão da própria atividade, uma por toque), e no máximo cinco por app,
/// contando as que estão na tela. O que não couber volta para quem chamou, que avisa do jeito comum.
@MainActor
struct LiveReminders {
    typealias Live = Activity<ReminderActivity>
    private static let limit = 5

    /// As respondidas há pouco, que ainda mostram a resposta: o estado que o iOS devolve demora a acompanhar.
    private static var closing = Set<Reminder.ID>()

    static var isBlocked: Bool { !ActivityAuthorizationInfo().areActivitiesEnabled }

    /// Deixa agendadas só estas, e na tela só o que ainda falta hoje.
    ///
    /// - Parameters:
    ///   - upcoming: em ordem. Vazia encerra tudo que ainda não apareceu.
    ///   - today: o que falta hoje, mesmo depois da hora.
    /// - Returns: os lembretes que o iOS aceitou.
    static func replace(with upcoming: [Reminder], today: [Reminder], photos: PhotoLibrary) async -> Set<Reminder.ID> {
        var wanted: [Reminder.ID: (reminder: Reminder, content: ReminderActivity.ContentState)] = [:]
        for reminder in upcoming.prefix(limit) + today where wanted[reminder.id] == nil {
            wanted[reminder.id] = (reminder, await content(of: reminder, photos))
        }
        var covered = Set<Reminder.ID>()
        for live in Live.activities {
            let item = wanted[live.attributes.id]
            switch live.activityState {
            case .pending:
                if let item, live.attributes == attributes(of: item.reminder), live.content.state == item.content,
                    live.attributes.start > .now {
                    covered.insert(live.attributes.id)
                } else {
                    await live.end(nil, dismissalPolicy: .immediate)
                }
            case .active, .stale:
                guard !closing.contains(live.attributes.id) else { continue }
                if let item {
                    covered.insert(live.attributes.id)
                    if live.content.state != item.content { await live.update(ActivityContent(state: item.content, staleDate: nil)) }
                } else {
                    await live.end(nil, dismissalPolicy: .immediate)
                }
            default: break
            }
        }
        for reminder in upcoming.prefix(limit) where !covered.contains(reminder.id) {
            guard let item = wanted[reminder.id], schedule(reminder, item.content) else { break }
            covered.insert(reminder.id)
        }
        let used = Set(Live.activities.compactMap(\.content.state.photo))
        await removePhotos(except: used)
        return covered
    }

    /// Mostra a resposta por um instante e sai da tela.
    static func close(_ id: Reminder.ID, answer: String) async {
        closing.insert(id)
        for live in Live.activities where live.attributes.id == id {
            var content = live.content.state
            content.answer = answer
            let final = ActivityContent(state: content, staleDate: nil)
            await live.update(final)
            await live.end(final, dismissalPolicy: .after(.now + 4))
        }
    }

    private static func schedule(_ reminder: Reminder, _ content: ReminderActivity.ContentState) -> Bool {
        let alert = AlertConfiguration(
            title: "\(reminder.title)", body: "\(reminder.body)", sound: .default)
        do {
            _ = try Live.request(
                attributes: attributes(of: reminder), content: ActivityContent(state: content, staleDate: nil), pushType: nil,
                style: .standard, alertConfiguration: alert, start: reminder.date)
            return true
        } catch {
            return false
        }
    }

    private static func attributes(of reminder: Reminder) -> ReminderActivity {
        ReminderActivity(
            id: reminder.id, start: reminder.date, day: reminder.day.key, meal: reminder.meal ?? "", vitamins: reminder.vitamins)
    }

    private static func content(of reminder: Reminder, _ photos: PhotoLibrary) async -> ReminderActivity.ContentState {
        guard let dish = reminder.dish else {
            return .init(
                name: reminder.name, time: Format.time(reminder.time), title: reminder.vitaminNames, detail: "", symbol: "pills",
                hasVitamins: true)
        }
        return .init(
            name: reminder.name, time: Format.time(reminder.time), title: dish.name,
            detail: reminder.vitaminNames.isEmpty ? "\(Format.number(dish.kcal)) kcal" : reminder.vitaminNames,
            symbol: reminder.planned?.symbol ?? "fork.knife", photo: await share(photos.image(of: dish)),
            hasVitamins: !reminder.vitamins.isEmpty)
    }

    // MARK: Fotos

    /// Deixa uma cópia pequena da foto onde a extensão enxerga. O mesmo nome é sempre a mesma imagem.
    private static func share(_ image: DishImage?) async -> String? {
        guard let image, let folder = SharedPhotos.folder else { return nil }
        let name =
            switch image {
            case .file(let url): url.deletingPathExtension().lastPathComponent + ".jpg"
            case .bundled(let name): name + ".jpg"
            }
        let file = folder.appending(path: name)
        if FileManager.default.fileExists(atPath: file.path) { return name }
        // O iOS recusa imagens maiores que o espaço em que aparecem.
        guard let full = await image.load(), let small = await full.byPreparingThumbnail(ofSize: CGSize(width: 220, height: 220)),
            let data = small.jpegData(compressionQuality: 0.85)
        else { return nil }
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Legível com o iPhone bloqueado.
        guard (try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil
        else { return nil }
        return name
    }

    @concurrent private static func removePhotos(except used: Set<String>) async {
        guard let folder = SharedPhotos.folder,
            let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        else { return }
        for file in files where !used.contains(file.lastPathComponent) { try? FileManager.default.removeItem(at: file) }
    }
}

extension Reminder {
    var dateComponents: DateComponents {
        var date = DateComponents(calendar: Calendar(identifier: .gregorian))
        let parts = day.key.split(separator: "-").compactMap { Int($0) }
        (date.year, date.month, date.day) = (parts[0], parts[1], parts[2])
        (date.hour, date.minute) = (minutes / 60, minutes % 60)
        return date
    }

    var date: Date { dateComponents.date ?? .distantFuture }
}
