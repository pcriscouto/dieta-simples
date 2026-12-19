import DietApplication
import DietDomain
import SwiftUI

/// A semana de uma refeição, com o que está marcado no app.
struct MealWeekCard: View {
    let week: MealWeek

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(week.name).display(.headline)
                Spacer(minLength: 8)
                Text(summary).font(.subheadline).foregroundStyle(.muted)
            }
            HStack(spacing: 0) {
                ForEach(week.days) { item in
                    VStack(spacing: 6) {
                        picture(item.mark).frame(width: 38, height: 38)
                        Text(item.day.weekday.shortName).font(.footnote).foregroundStyle(.muted)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(item.day.weekday.name), \(label(item.mark))")
                }
            }
        }
        .padding(16)
        .background(.white, in: .rect(cornerRadius: 22))
    }

    /// Um dia sem marca não é um dia fora do plano.
    private var summary: String {
        let open = week.countedDays - week.settledCount
        return open > 0 ? "\(week.plannedCount) no plano, \(open) sem marca" : "\(week.plannedCount) de \(week.countedDays) no plano"
    }

    @ViewBuilder private func picture(_ mark: MealWeek.Mark) -> some View {
        switch mark {
        case .planned(let dish): Plate(dish: dish)
        case .other: MissingPlate(symbol: "pencil")
        case .skipped: MissingPlate(symbol: "forward.end")
        case .open: MissingPlate(symbol: nil)
        case .absent: Color.clear
        }
    }

    private func label(_ mark: MealWeek.Mark) -> String {
        switch mark {
        case .planned(let dish): "no plano, \(dish.name)"
        case .other(let dish): "outra coisa, \(dish.name)"
        case .skipped: "pulou"
        case .open: "sem marca"
        case .absent: "não tem no cardápio"
        }
    }
}

/// O que a pessoa contou que comeu. Cada comida entra no dia com o próprio botão, na hora que aparece.
struct EatenCard: View {
    @Environment(PhotoLibrary.self) private var photos
    struct Place {
        let status: EatenIdea.Status
        /// "Agora", "Com o almoço", "Jantar"
        let moment: String
        /// Depois de registrada, a que estiver em Hoje.
        let minutes: Int
        /// Ninguém comeu mais tarde do que agora.
        let latest: Int
    }

    let ideas: [EatenIdea]
    let estimated: [String]
    let place: (EatenIdea) -> Place
    let onTime: (EatenIdea, Int) -> Void
    let onEat: (EatenIdea) -> Void
    let onUndo: (EatenIdea) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(ideas) { idea in
                if idea.id != ideas.first?.id { Hairline() }
                row(idea, place(idea))
            }
            if !estimated.isEmpty {
                Text("Valores estimados pelo ChatGPT: \(estimated.map(\.lowercasedFirst).joinedInPortuguese).")
                    .font(.footnote).foregroundStyle(.muted)
            }
        }
        .padding(16)
        .background(.white, in: .rect(cornerRadius: 22))
    }

    private func row(_ idea: EatenIdea, _ place: Place) -> some View {
        // Sem foto do prato, cada comida aparece com o desenho dela.
        let isDrawn = idea.isUnsure || idea.isOther && photos.image(of: idea.dish) == nil && FoodRow.fits(idea.dish)
        return VStack(alignment: .leading, spacing: 12) {
            if place.status == .open {
                TimeLine(moment: place.moment, minutes: idea.minutes, latest: place.latest) { onTime(idea, $0) }
                    .overlay(alignment: .trailing) { if isDrawn { kcal(idea).display(.headline) } }
            }
            if isDrawn {
                FoodRow(foods: Array(idea.dish.items.prefix(4)), isUnsure: idea.isUnsure)
            } else {
                HStack(spacing: 14) {
                    Plate(dish: idea.dish, symbol: MealSymbol.at(idea.minutes)).frame(width: 60)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(idea.dish.name).dish(.title3)
                        kcal(idea).font(.subheadline).foregroundStyle(.muted)
                        Text(idea.dish.summary.uppercasedFirst).font(.subheadline).foregroundStyle(.muted)
                    }
                }
            }
            switch place.status {
            case .open:
                Button("Comi") { onEat(idea) }
                    .display(.headline)
                    .buttonStyle(.pill(.filled, height: 50))
                    .accessibilityLabel("Comi: \(idea.dish.name)")
            case .registered:
                HStack(spacing: 10) {
                    Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(.leaf)
                    Text("Em Hoje, \(Format.time(place.minutes))").fontWeight(.semibold)
                    Spacer(minLength: 4)
                    Button("Desfazer") { onUndo(idea) }.fontWeight(.bold).frame(minHeight: 44)
                        .accessibilityLabel("Desfazer: \(idea.dish.name)")
                }
                .padding(.horizontal, 16)
                .frame(minHeight: 50)
                .background(.soft, in: .capsule)
            case .settled:
                Text("\(place.moment) já tem marca em Hoje.").font(.subheadline).foregroundStyle(.muted)
            case .outdated:
                Text("O cardápio mudou depois disso. Conte de novo.").font(.subheadline).foregroundStyle(.muted)
            }
        }
    }

    private func kcal(_ idea: EatenIdea) -> some View {
        Text("\(Format.number(idea.dish.kcal)) kcal").monospacedDigit().contentTransition(.numericText(value: Double(idea.dish.kcal)))
    }
}

/// Uma proposta para o cardápio: o que entra, o que sai e o botão que aceita.
struct ChangeCard: View {
    enum State: Equatable {
        case open
        /// O cardápio mudou depois da proposta.
        case outdated
        case accepted(onlyToday: Bool, canUndo: Bool)
    }

    let changes: [MealChange]
    /// Os alimentos com calorias estimadas pelo ChatGPT.
    let estimated: [String]
    let plans: [DayPlan]
    let state: State
    let onUse: () -> Void
    let onUndo: () -> Void

    /// A mesma mudança em vários cardápios aparece uma vez só.
    private struct Group: Identifiable {
        let id: Int
        let change: MealChange
        var plans: [String]
    }

    private var groups: [Group] {
        var groups: [Group] = []
        for change in changes {
            let name = plans.first { $0.id == change.plan }?.name ?? ""
            if let index = groups.firstIndex(where: { isSame($0.change, change) }) {
                groups[index].plans.append(name)
            } else {
                groups.append(Group(id: groups.count, change: change, plans: [name]))
            }
        }
        return groups
    }

    private func isSame(_ a: MealChange, _ b: MealChange) -> Bool {
        a.before.name == b.before.name && a.before.minutes == b.before.minutes && a.after.minutes == b.after.minutes
            && a.dish?.old == b.dish?.old && a.dish?.new == b.dish?.new && a.removed.map(\.slug) == b.removed.map(\.slug)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(groups) { group in
                if group.id > 0 { Hairline() }
                section(group)
            }
            if !estimated.isEmpty {
                Text("Valores estimados pelo ChatGPT: \(estimated.map(\.lowercasedFirst).joinedInPortuguese).")
                    .font(.footnote).foregroundStyle(.muted)
            }
            footer
        }
        .padding(16)
        .background(.white, in: .rect(cornerRadius: 22))
    }

    private func section(_ group: Group) -> some View {
        let change = group.change
        return VStack(alignment: .leading, spacing: 10) {
            Text("\(change.before.name), \(group.plans.joinedInPortuguese)").font(.subheadline.weight(.semibold)).foregroundStyle(.leaf)
            if let dish = change.dish {
                HStack(spacing: 14) {
                    Plate(dish: dish.new).frame(width: 64)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(dish.new.name).dish(.title3)
                        Text("\(Format.number(dish.new.kcal)) kcal, \(dish.new.macros.text)").font(.subheadline).foregroundStyle(.muted)
                    }
                }
                DiffBox(old: dish.old, new: dish.new)
            }
            if !change.removed.isEmpty { removal(change) }
            if change.before.minutes != change.after.minutes {
                HStack(spacing: 10) {
                    Text(Format.time(change.before.minutes)).strikethrough().foregroundStyle(.muted)
                    Image(systemName: "arrow.right").font(.footnote.weight(.semibold)).foregroundStyle(.muted)
                    Text(Format.time(change.after.minutes))
                }
                .display(.title3)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Das \(Format.time(change.before.minutes)) para as \(Format.time(change.after.minutes))")
            }
        }
    }

    /// O que sai, riscado e apagado; embaixo, o que fica.
    private func removal(_ change: MealChange) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(change.removed.enumerated()), id: \.offset) { _, dish in
                HStack(spacing: 12) {
                    Plate(dish: dish).frame(width: 44).saturation(0).opacity(0.55)
                    Text(dish.name).font(.body.weight(.semibold)).strikethrough().foregroundStyle(.muted)
                    Spacer(minLength: 0)
                    Image(systemName: "minus.circle.fill").foregroundStyle(Color.tomato)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Sai \(dish.name)")
            }
            Text("Ficam: \(change.after.options.map(\.name).joinedInPortuguese).")
                .font(.subheadline)
                .foregroundStyle(.muted)
        }
    }

    @ViewBuilder private var footer: some View {
        switch state {
        case .open:
            VStack(spacing: 8) {
                Button("Usar no cardápio", action: onUse).display(.headline).buttonStyle(.pill(.filled, height: 50))
                Text("Vale de hoje em diante.").font(.footnote).foregroundStyle(.muted)
            }
        case .outdated:
            Text("O cardápio mudou depois desta ideia. Peça de novo para usar.").font(.subheadline).foregroundStyle(.muted)
        case .accepted(let onlyToday, let canUndo):
            HStack(spacing: 10) {
                Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(.leaf)
                Text(onlyToday ? "Só hoje" : "No cardápio").fontWeight(.semibold)
                Spacer(minLength: 4)
                if canUndo { Button("Desfazer", action: onUndo).fontWeight(.bold).frame(minHeight: 44) }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 50)
            .background(.soft, in: .capsule)
            if canUndo { PhotoOffer(dishes: changes.compactMap(\.dish?.new)) }
        }
    }
}

/// Pratos para somar às opções de uma refeição. Cada um entra com o próprio botão.
struct OptionsCard: View {
    enum State { case open, added, outdated
        /// Já havia um prato com este nome.
        case known
    }

    let ideas: [OptionIdea]
    let estimated: [String]
    let plans: [DayPlan]
    let state: (OptionIdea) -> State
    let onAdd: (OptionIdea) -> Void
    let onUndo: (OptionIdea) -> Void

    private var title: String {
        let found = (ideas.first?.places ?? []).compactMap { place in
            plans.first { $0.id == place.plan }.map { plan in (plan.meals.first { $0.id == place.meal }?.name, plan.name) }
        }
        let meal = found.first?.0 ?? "Refeição"
        return plans.count == found.count ? meal : "\(meal), \(found.map(\.1).joinedInPortuguese)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.leaf)
            ForEach(Array(ideas.enumerated()), id: \.offset) { index, idea in
                if index > 0 { Hairline() }
                row(idea)
            }
            if !estimated.isEmpty {
                Text("Valores estimados pelo ChatGPT: \(estimated.map(\.lowercasedFirst).joinedInPortuguese).")
                    .font(.footnote).foregroundStyle(.muted)
            }
        }
        .padding(16)
        .background(.white, in: .rect(cornerRadius: 22))
    }

    private func row(_ idea: OptionIdea) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Plate(dish: idea.dish).frame(width: 64)
                VStack(alignment: .leading, spacing: 1) {
                    Text(idea.dish.name).dish(.title3)
                    Text("\(Format.number(idea.dish.kcal)) kcal, \(idea.dish.macros.text)").font(.subheadline).foregroundStyle(.muted)
                }
            }
            Text(idea.dish.summary.uppercasedFirst).font(.subheadline)
            switch state(idea) {
            case .open:
                Button("Adicionar às opções") { onAdd(idea) }
                    .font(.body.weight(.semibold))
                    .buttonStyle(.pill(.soft, height: 48))
                    .accessibilityLabel("Adicionar às opções: \(idea.dish.name)")
            case .added, .known:
                HStack(spacing: 10) {
                    Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(.leaf)
                    Text("Nas opções").fontWeight(.semibold)
                    Spacer(minLength: 4)
                    if state(idea) == .added {
                        Button("Desfazer") { onUndo(idea) }.fontWeight(.bold).frame(minHeight: 44)
                            .accessibilityLabel("Desfazer: \(idea.dish.name)")
                    }
                }
                .frame(minHeight: 48)
                if state(idea) == .added { PhotoOffer(dishes: [idea.dish]) }
            case .outdated:
                Text("O cardápio mudou depois desta ideia. Peça de novo.").font(.subheadline).foregroundStyle(.muted)
            }
        }
    }
}

/// O que sai, o que entra e o que fica igual.
private struct DiffBox: View {
    let old: MealOption
    let new: MealOption

    var body: some View {
        let diff = DishDiff(old, new)
        VStack(alignment: .leading, spacing: 6) {
            if !diff.removed.isEmpty { line("minus", "Sai", diff.removed, isOut: true) }
            if !diff.added.isEmpty { line("plus", "Entra", diff.added, isOut: false) }
            if !diff.kept.isEmpty {
                Text("Continua igual: \(diff.kept.map(\.name.lowercasedFirst).joinedInPortuguese).").font(.subheadline).foregroundStyle(.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(.ground, in: .rect(cornerRadius: 16))
    }

    private func line(_ symbol: String, _ label: String, _ foods: [FoodPortion], isOut: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol).font(.footnote.weight(.bold)).foregroundStyle(isOut ? Color.muted : .leaf).frame(width: 16)
            Text(foods.map(\.text).joinedInPortuguese).strikethrough(isOut).foregroundStyle(isOut ? Color.muted : .ink)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(foods.map(\.text).joinedInPortuguese)")
    }
}
