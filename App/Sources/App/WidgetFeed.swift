import DietApplication
import DietDomain
import DietGlance
import WidgetKit

/// Mantém os widgets em dia e executa os botões deles.
final class WidgetFeed {
    private unowned let model: AppModel
    private var diary = Diary()
    private var days: [CalendarDay] = []
    private var answer: Glance.Answer?
    /// O que os widgets já mostram; `nil` até a primeira entrega desta abertura.
    private var delivered: Glance?
    private var work: Task<Void, Never>?

    init(model: AppModel) { self.model = model }

    func start() {
        WidgetAction.perform = { [weak self] in await self?.perform($0) }
    }

    func follow(_ change: Change) {
        (diary, days) = (change.diary, change.upcoming)
        update()
    }

    /// Grava o resumo e só então avisa o iOS. Um pedido mais novo espera o anterior terminar.
    private func update() {
        let previous = work
        work = Task {
            await previous?.value
            let images = photos()
            var names: [String: String] = [:]
            for (slug, image) in images { names[slug] = await SharedPhotos.widgets.share(image) }
            let glance = Glance(diary, days: days, answer: answer, symbol: \.symbol) { names[$0.slug] }
            guard glance != delivered, (try? GlanceFile.write(glance)) != nil else { return }
            delivered = glance
            WidgetCenter.shared.reloadAllTimelines()
            ControlCenter.shared.reloadAllControls()
            await SharedPhotos.widgets.keepOnly(Set(names.values))
        }
    }

    /// As fotos dos pratos destes dias. Quando uma delas muda, atualiza de novo.
    private func photos() -> [String: DishImage] {
        let dishes = days.compactMap { diary.overview(of: $0) }.flatMap(\.meals).map(\.dish)
        return withObservationTracking {
            dishes.reduce(into: [:]) { $0[$1.slug] = model.photos.image(of: $1) }
        } onChange: { [weak self] in
            // Avisa antes da mudança; a tarefa roda depois dela.
            Task { @MainActor in self?.update() }
        }
    }

    private func perform(_ action: WidgetAction) async {
        let now = Date.now.timeIntervalSince1970
        switch action {
        case .drink:
            model.edit("widget: água") { $0.addWater(WidgetAction.drinkMl, on: $1) }
        case .eat(let meal, let day):
            // Um segundo toque por engano cairia na refeição seguinte, que já tomou o lugar desta.
            if let answer, answer.meal != nil, answer.meal != meal, now < answer.time + 2 { return }
            answer = .init(time: now, meal: meal)
            model.edit("widget: comeu", dayKey: day) { [model] in $0.complete(meal: meal, vitamins: [], on: $1, at: model.time(on: $1)) }
        case .undo(let meal, let day):
            answer = nil
            model.edit("widget: desfez", dayKey: day) { diary, day in
                guard let entry = diary.overview(of: day)?.meals.first(where: { $0.id == meal }), entry.isEaten else { return }
                diary.toggleMeal(entry, on: day)
            }
        case .take(let doses, let group, let day):
            answer = .init(time: now, doses: group)
            model.edit("widget: vitaminas", dayKey: day) { $0.complete(meal: nil, vitamins: doses, on: $1) }
        }
        // O iOS suspende o app quando esta função termina: antes, tudo precisa estar gravado.
        model.flush()
        await work?.value
    }
}
