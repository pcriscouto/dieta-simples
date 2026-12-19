import DietApplication
import DietDomain
import DietExchange
import SwiftUI

struct DishArt: View {
    @Environment(PhotoLibrary.self) private var photos
    let dish: MealOption

    var body: some View {
        Group {
            if photos.image(of: dish) == nil,
               let food = SpokenFood.all(in: dish.items.map(\.name).joined(separator: " ")).first {
                Circle().fill(.white)
                    .overlay { Circle().fill(Color.ground).padding(7) }
                    .overlay {
                        GeometryReader { proxy in
                            Text(food.emoji).font(.system(size: proxy.size.width * 0.55))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
            } else {
                Plate(dish: dish)
            }
        }.shadow(color: .black.opacity(0.16), radius: 7, y: 6).accessibilityHidden(true)
    }
}

private extension MealOption {
    func value(_ measure: Measure) -> Double? {
        guard !macros.isMinimum(measure) else { return nil }
        return switch measure {
        case .calories: Double(kcal)
        case .protein: macros.proteinG.rounded()
        case .carbs: macros.carbsG.rounded()
        case .fat: macros.fatG.rounded()
        default: nil
        }
    }
}

/// Uma refeição por galeria. A comparação fica congelada até confirmar ou voltar.
struct DishGallery: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let ideas: [OptionIdea]
    let estimated: [String]
    @State private var index = 0
    @State private var comparing: Comparison?
    @State private var edits: [Int: Receipt] = [:]
    @State private var expanded = false
    @State private var outdated = false

    init(ideas: [OptionIdea], estimated: [String]) {
        self.ideas = ideas
        self.estimated = estimated
    }

    init(plan: DayPlan, meal: Meal) {
        let place = OptionIdea.Place(plan: plan.id, meal: meal.id)
        self.init(ideas: meal.options.map { OptionIdea(places: [place], dish: $0) }, estimated: [])
    }

    private struct Comparison: Identifiable {
        let id = UUID()
        let proposal: DishProposal
    }

    private struct Receipt {
        let edit: MenuEdit
        let title: String
    }

    var body: some View {
        if ideas.indices.contains(index), let place = ideas[index].places.first,
           let proposal = DishProposal(model.diary, place: place, dish: ideas[index].dish, today: model.today) {
            VStack(spacing: 10) {
                VStack(spacing: 14) {
                    Text("\(proposal.meal.name) · \(index + 1) de \(ideas.count)")
                        .font(.subheadline.bold()).foregroundStyle(.leaf)
                    carousel
                    Text(proposal.dish.name).dish(.title).multilineTextAlignment(.center)
                    if let why = ideas[index].why {
                        Text(why).font(.subheadline).foregroundStyle(.muted).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 8)
                    }
                    HStack(spacing: 0) {
                        ForEach([Measure.calories, .protein, .carbs], id: \.self) { measure in
                            if measure != .calories { Divider().frame(height: 32) }
                            VStack(spacing: 4) {
                                Text(proposal.dish.value(measure).map(measure.text) ?? "—")
                                    .font(.headline).monospacedDigit()
                                Text(measure.name).font(.caption).foregroundStyle(.muted)
                            }.frame(maxWidth: .infinity)
                        }
                    }
                    Button(expanded ? "Ocultar ingredientes" : "Ver ingredientes e porções") { expanded.toggle() }
                        .font(.subheadline.bold()).frame(minHeight: 44)
                    if expanded {
                        ForEach(Array(proposal.dish.items.enumerated()), id: \.offset) { _, item in
                            HStack {
                                Text(item.name)
                                Spacer()
                                Text(item.amount.text).foregroundStyle(.muted)
                            }.font(.subheadline)
                        }
                    }
                    if !estimated.isEmpty {
                        Text("Valores estimados pelo ChatGPT para \(estimated.joinedInPortuguese).").font(.footnote).foregroundStyle(.muted)
                    }
                    if let receipt = edits[index], model.diary.canUndo(receipt.edit, today: model.today) {
                        HStack {
                            Text(receipt.title).font(.subheadline.bold())
                            Spacer()
                            Button("Desfazer") {
                                model.edit("desfez a escolha do prato") { $0.undo(receipt.edit, today: $1) }
                                edits[index] = nil
                            }.frame(minHeight: 44).accessibilityLabel("Desfazer: \(proposal.dish.name)")
                        }
                        PhotoOffer(dishes: [proposal.dish])
                    } else if !proposal.actions.isEmpty {
                        Button("Comparar com o meu prato") { comparing = Comparison(proposal: proposal) }
                            .display(.headline).buttonStyle(.pill(.filled, height: 50))
                    } else {
                        Text("Seu prato atual").font(.headline).foregroundStyle(.leaf)
                    }
                }
                .padding(16)
                .background {
                    RadialGradient(colors: [Color.green.opacity(0.13), .clear], center: UnitPoint(x: 0.5, y: 0.27),
                                   startRadius: 30, endRadius: 175).background(.white)
                }
                .clipShape(.rect(cornerRadius: 28))
                if ideas.count > 1 {
                    if let light = ideas.indices.min(by: { ideas[$0].dish.kcal < ideas[$1].dish.kcal }),
                       ideas[light].dish.kcal < proposal.dish.kcal {
                        jump("Ver a menos calórica", to: light)
                    }
                    if ideas.allSatisfy({ !$0.dish.macros.isMinimum(.protein) }),
                       let high = ideas.indices.max(by: { ideas[$0].dish.macros.proteinG < ideas[$1].dish.macros.proteinG }),
                       ideas[high].dish.macros.proteinG > proposal.dish.macros.proteinG {
                        jump("Ver a mais proteica", to: high)
                    }
                }
            }
            .sheet(item: $comparing) { snapshot in
                DishComparison(proposal: snapshot.proposal) { action in
                    var edit: MenuEdit?
                    model.edit(action.rawValue) { edit = $0.use(snapshot.proposal, as: action, today: $1) }
                    comparing = nil
                    if let edit {
                        let title = switch action {
                        case .once: "Trocado só hoje"
                        case .add: "Nas opções"
                        case .usual: "Novo prato de sempre"
                        }
                        edits[index] = Receipt(edit: edit, title: title)
                    } else { outdated = true }
                }
            }
            .alert("O dia ou o cardápio mudou. Compare novamente.", isPresented: $outdated) {}
            .sensoryFeedback(.success, trigger: edits.count) { $1 > $0 }
        } else {
            Text("O cardápio mudou. Peça novas ideias.").font(.subheadline)
        }
    }

    private func jump(_ title: String, to target: Int) -> some View {
        Button(title, systemImage: "sparkles") { move(to: target) }
            .font(.subheadline.weight(.medium)).padding(.horizontal, 16).frame(minHeight: 44)
            .overlay { Capsule().stroke(Color.leaf.opacity(0.18)) }
    }

    private func move(to target: Int) {
        withAnimation(reduceMotion ? nil : .snappy) {
            expanded = false
            index = (target + ideas.count) % ideas.count
        }
    }

    private var carousel: some View {
        VStack(spacing: 10) {
            GeometryReader { proxy in
                let width = proxy.size.width
                ZStack {
                    ForEach(ideas.count > 1 ? [-1, 0, 1] : [0], id: \.self) { delta in
                        let dish = ideas[(index + delta + ideas.count) % ideas.count].dish
                        DishArt(dish: dish)
                            .frame(width: min(188, width * 0.6)).id(dish.slug)
                            .scaleEffect(delta == 0 ? 1 : 0.8).opacity(delta == 0 ? 1 : 0.55)
                            .offset(x: CGFloat(delta) * (width * 0.5 + 46))
                    }
                }.frame(width: width, height: proxy.size.height)
            }
            .frame(height: 192).contentShape(.rect)
            .simultaneousGesture(DragGesture(minimumDistance: 22).onEnded { drag in
                if abs(drag.translation.width) > abs(drag.translation.height) { move(to: index + (drag.translation.width < 0 ? 1 : -1)) }
            }, including: ideas.count > 1 ? .all : .subviews)
            .overlay {
                if ideas.count > 1 {
                    HStack {
                        arrow(-1)
                        Spacer()
                        arrow(1)
                    }
                }
            }
            if ideas.count > 1 {
                HStack(spacing: 5) {
                    ForEach(ideas.indices, id: \.self) { i in
                        Capsule().fill(Color.leaf.opacity(i == index ? 1 : 0.2)).frame(width: i == index ? 18 : 6, height: 6)
                    }
                }.accessibilityHidden(true)
            }
        }
    }

    private func arrow(_ step: Int) -> some View {
        Button { move(to: index + step) } label: {
            Image(systemName: step > 0 ? "chevron.right" : "chevron.left")
                .frame(width: 44, height: 44).background(.regularMaterial, in: .circle)
        }.accessibilityLabel(step > 0 ? "Próximo prato" : "Prato anterior")
    }
}

private struct DishComparison: View {
    @Environment(\.dismiss) private var dismiss
    let proposal: DishProposal
    let confirm: (DishProposal.Action) -> Void
    @State private var selection: DishProposal.Action?

    private var action: DishProposal.Action { selection ?? proposal.actions.first ?? .add }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 6) {
                        Text("Como fica a").display(.title2)
                        Text("troca?").font(.system(.title, design: .serif).italic()).foregroundStyle(.leaf)
                    }
                    HStack(alignment: .top) {
                        dish(proposal.current, title: proposal.open ? "Seu prato" : "Prato de sempre")
                        Image(systemName: "arrow.right").foregroundStyle(.leaf).padding(.top, 36)
                        dish(proposal.dish, title: "Nova opção")
                    }
                    VStack(spacing: 12) {
                        table
                        if let total = proposal.planned, proposal.current != proposal.dish {
                            Divider()
                            let after = total - proposal.current.kcal + proposal.dish.kcal
                            let impact = action == .add
                                ? "O total previsto de hoje continua em \(Format.number(total)) kcal."
                                : "Com a troca, o total previsto de hoje passa de \(Format.number(total)) para \(Format.number(after)) kcal."
                            Label(impact, systemImage: "sparkles").font(.subheadline)
                        }
                    }.padding().background(.white, in: .rect(cornerRadius: 24))
                    Text("Como você quer usar este prato?").font(.headline)
                    VStack(spacing: 3) {
                        ForEach(proposal.actions, id: \.self) { choice in
                            Button {
                                selection = choice
                            } label: {
                                Label(choice.rawValue, systemImage: action == choice ? "largecircle.fill.circle" : "circle")
                                    .font(.body.weight(action == choice ? .semibold : .regular))
                                    .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                                    .foregroundStyle(action == choice ? Color.leaf : .ink)
                                    .background(Color.leaf.opacity(action == choice ? 0.09 : 0), in: .rect(cornerRadius: 14))
                            }.accessibilityAddTraits(action == choice ? .isSelected : [])
                        }
                    }
                }.padding()
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    Button(buttonTitle) { confirm(action) }.display(.headline).buttonStyle(.pill(.filled, height: 52))
                    Text(explanation).font(.footnote).foregroundStyle(.muted).multilineTextAlignment(.center)
                }.padding(.horizontal).padding(.vertical, 8).background(Color.ground)
            }
            .background(Color.ground)
            .navigationTitle("\(proposal.meal.name) · \(proposal.plan)").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fechar", systemImage: "xmark") { dismiss() } }
        }
    }

    private var buttonTitle: String {
        switch action {
        case .once: "Confirmar troca de hoje"
        case .add: "Confirmar adição"
        case .usual: "Confirmar prato de sempre"
        }
    }

    private var explanation: String {
        switch action {
        case .once: "Amanhã, seu cardápio segue igual."
        case .add: "Guarda a opção sem trocar o prato escolhido."
        case .usual: proposal.open ? "Muda o prato de hoje e dos próximos dias deste cardápio." : "Vale para os próximos dias deste cardápio."
        }
    }

    private func dish(_ option: MealOption, title: String) -> some View {
        VStack {
            DishArt(dish: option).frame(width: 88)
            Text(title).font(.caption).foregroundStyle(.muted)
            Text(option.name).font(.subheadline.bold()).multilineTextAlignment(.center)
        }.frame(maxWidth: .infinity)
    }

    private var table: some View {
        Grid(horizontalSpacing: 10, verticalSpacing: 12) {
            GridRow {
                Text("Por prato").gridColumnAlignment(.leading)
                Text("Atual")
                Text("Novo")
                Text("Saldo")
            }.font(.caption).foregroundStyle(.muted)
            ForEach([Measure.calories, .protein, .carbs, .fat], id: \.self) { measure in
                let old = proposal.current.value(measure)
                let new = proposal.dish.value(measure)
                GridRow {
                    Text(measure.name).frame(maxWidth: .infinity, alignment: .leading)
                    Text(old.map(measure.number) ?? "—")
                    Text(new.map(measure.number) ?? "—").bold()
                    if let old, let new {
                        Text((new > old ? "+" : "") + measure.text(new - old)).bold().foregroundStyle(.leaf)
                    } else { Text("—") }
                }.accessibilityElement(children: .combine)
            }
        }.font(.subheadline).monospacedDigit().minimumScaleFactor(0.8)
    }
}
