import DietApplication
import DietDomain
import DietExchange
import SwiftUI

struct ChatStart: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage(ChatSharing.Key.log) private var sharesLog = true
    @AppStorage(ChatSharing.Key.diet) private var sharesDiet = true
    @State private var exploring: Meal?
    @State private var showDay = false
    @State private var creating = false
    let variation: Int
    let hasDraft: Bool
    let editing: Bool
    var listener: Listener?
    let link: Namespace.ID
    let write: (String) -> Void
    let send: (String) -> Void

    var body: some View {
        TimelineView(.everyMinute) { _ in
            let start = ConversationStart(model.diary, today: model.today, minutes: model.currentMinutes,
                                          sharesLog: sharesLog, sharesDiet: sharesDiet)
            VStack(spacing: editing ? 8 : hasDraft ? 26 : 16) {
                Button { explore(start) } label: {
                    DishOrbit(current: start.meal?.dish, dishes: sharesDiet ? model.diet?.dishes ?? [] : [],
                              listener: listener, link: link)
                        .scaleEffect(editing ? 0.70 : hasDraft ? 1.14 : 1)
                        .frame(height: editing ? 114 : 158)
                }
                .buttonStyle(OrbitStyle())
                .accessibilityLabel(start.meal.map { "\($0.meal.name), \($0.dish.name), Ver opções" } ?? "Explorar o cardápio")
                .disabled(!sharesDiet || hasDraft)
                .accessibilityHidden(hasDraft)
                let opening = start.opening(variation: variation)
                VStack(spacing: 1) {
                    Text(opening.title).display(.title)
                    Text(opening.invitation)
                        .font(.system(.title, design: .serif).italic()).foregroundStyle(.leaf)
                        .lineLimit(typeSize.isAccessibilitySize ? nil : 2).minimumScaleFactor(0.85)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                if !hasDraft {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: typeSize >= .xxLarge ? 1 : 2), spacing: 10) {
                        tile("Explorar pratos", "fork.knife", primary: true) { explore(start) }
                        tile("Trocar uma refeição", "arrow.left.arrow.right") { write("Quero trocar ") }
                        tile("Ajustar minha dieta", "slider.horizontal.3") { write("Quero ajustar minha dieta para ") }
                        tile("Usar o que tenho", "basket") { write("Tenho em casa: ") }
                        tile("Criar uma dieta", "sparkles") { creating = true }
                        if sharesLog {
                            tile("Ver meus resultados", "chart.bar") { showDay = true }
                        }
                    }
                    .transition(AsymmetricTransition(insertion: Mist(rise: 28, scale: 0.92), removal: Mist(scale: 0.92).animation(.easeOut(duration: 0.18))))
                }
                if !hasDraft, let record = start.record {
                    Button { showDay = true } label: {
                        HStack {
                            Text("Hoje · \(record.spoken(.calories))")
                            Image(systemName: "chevron.right")
                        }.font(.footnote.weight(.medium)).foregroundStyle(.muted).frame(minHeight: 44)
                    }.accessibilityLabel("Hoje, Ver resumo, \(record.spoken(.calories))")
                        .transition(.mist)
                    if start.finished, let summary = start.suggestion { Text(summary).font(.callout) }
                }
                if !hasDraft {
                    VStack(spacing: 0) {
                        if !start.finished, let question = start.suggestion {
                            row(question, "sparkles") { send(question) }
                        }
                        row("Contar o que comi", "plus.circle") { write("Comi ") }
                        if sharesDiet {
                            row("Ter mais opções", "fork.knife") { write("Quero mais opções de ") }
                            row("Mudar os horários", "clock") { write("Quero mudar o horário ") }
                        }
                        if sharesLog {
                            row("Como foi meu dia ontem?", "clock.arrow.circlepath") { send("Como foi meu dia ontem?") }
                            row("Como foi minha semana?", "calendar") { send("Como foi minha semana?") }
                        }
                    }.padding(.horizontal, 16).background(.white, in: .rect(cornerRadius: 22))
                        .transition(AsymmetricTransition(insertion: Mist(rise: 40, scale: 0.92), removal: Mist(scale: 0.92).animation(.easeOut(duration: 0.18))))
                }
            }
            .sheet(item: $exploring) { meal in
                MealExplorer(selected: meal.id) { question in
                    exploring = nil
                    send(question)
                }
            }
            .sheet(isPresented: $showDay) {
                FittedSheet {
                    VStack {
                        DayCard(record: model.diary.record(of: model.today), today: model.today, yesterday: nil, measure: nil)
                        Button("Fechar") { showDay = false }.frame(minHeight: 44)
                    }
                }
            }
            .fullScreenCover(isPresented: $creating) { ImportView(creating: true) { creating = false } }
        }
    }

    private func explore(_ start: ConversationStart) {
        guard sharesDiet, let meal = start.meal?.meal ?? model.diary.plan(on: model.today)?.meals.first else {
            write("Quero ideias de pratos para ")
            return
        }
        exploring = meal
    }

    private func tile(_ title: String, _ symbol: String, primary: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: symbol).font(.title3).foregroundStyle(primary ? .white : Color.leaf)
                Text(title).font(.subheadline.weight(.semibold)).minimumScaleFactor(0.85)
                    .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(primary ? .white : Color.ink)
            .padding(13).frame(maxWidth: .infinity, minHeight: 80, alignment: .leading)
            .background(primary ? Color.leaf : .white.opacity(0.94), in: .rect(cornerRadius: 20))
            .shadow(color: .black.opacity(0.05), radius: 5, y: 3)
        }.buttonStyle(.plain).accessibilityLabel(title)
    }

    private func row(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).frame(width: 22).foregroundStyle(.leaf)
                Text(title).font(.subheadline.weight(.medium)).multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.muted)
            }.frame(minHeight: 50).contentShape(.rect)
        }.buttonStyle(.plain).accessibilityLabel(title)
    }
}

private struct MealExplorer: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var selected: Meal.ID
    let send: (String) -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                if let plan = model.diary.plan(on: model.today),
                   let meal = plan.meals.first(where: { $0.id == selected }) {
                    VStack(spacing: 16) {
                        Picker("Refeição", selection: $selected) {
                            ForEach(plan.meals) { meal in Text(meal.name).tag(meal.id) }
                        }.pickerStyle(.menu)
                        DishGallery(plan: plan, meal: meal).id(meal.id)
                        Button("Pedir novas ideias ao ChatGPT", systemImage: "sparkles") {
                            send("Quero três novas opções para \(meal.name.lowercasedFirst) no cardápio \(plan.name).")
                        }.frame(minHeight: 44)
                    }.padding()
                } else {
                    ContentUnavailableView("O cardápio mudou", systemImage: "calendar", description: Text("Volte e escolha outra refeição."))
                }
            }
            .background(Color.ground)
            .navigationTitle("Explorar pratos").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fechar") { dismiss() } }
        }
    }
}

/// Continua como ilustração quando o campo ocupa o foco.
private struct OrbitStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.85 : 1)
    }
}

private struct DishOrbit: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var floating = false
    let current: MealOption?
    let dishes: [MealOption]
    let listener: Listener?
    let link: Namespace.ID

    var body: some View {
        let others = (dishes + Diet.example.dishes).filter { $0 != current }
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack {
                ForEach([-12, 14], id: \.self) { angle in
                    Ellipse().stroke(angle < 0 ? Color.leaf.opacity(0.12) : .white, lineWidth: 1.3)
                        .frame(width: width * 1.3, height: 110).rotationEffect(.degrees(Double(angle)))
                }
                .mask(LinearGradient(colors: [.clear, .black, .black, .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: width * 1.1, height: 320))
                ForEach(0..<3, id: \.self) { index in
                    let main = index == 0
                    let dish = main ? current ?? others[0] : others[index]
                    DishArt(dish: dish)
                        .modifier(Morph(link: main ? link : nil))
                        .modifier(VoicePulse(listener: listener, waves: main))
                        .frame(width: main ? min(148, width * 0.44) : min(80, width * 0.22))
                        .offset(x: width * [0, -0.37, 0.36][index], y: [0, 28, -26][index] + (floating && !main ? -6 : 0))
                }
                Image(systemName: "sparkles").foregroundStyle(.leaf).offset(x: -width * 0.24, y: -52)
                Image(systemName: "sparkle").foregroundStyle(.orange).offset(x: width * 0.26, y: 48)
            }.frame(width: width, height: 158)
        }
        .frame(height: 158)
        .onChange(of: reduceMotion, initial: true) {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { floating = !reduceMotion }
        }
    }
}
