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
    /// Tudo entra em sequência, subindo de leve, ao abrir a Conversa.
    @State private var appeared = false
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
                                          sharesLog: sharesLog, sharesDiet: sharesDiet, recent: model.lastDays(8))
            VStack(spacing: editing ? 8 : hasDraft ? 26 : 16) {
                Aura(listener: listener, link: link)
                    .frame(width: editing ? 40 : 58, height: editing ? 40 : 58)
                    .frame(height: editing ? 48 : 76)
                    .rise(appeared, after: 0)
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
                .rise(appeared, after: 0.05)
                // A opinião vem antes dos atalhos: é o que o app tem a dizer agora.
                if !hasDraft, let note = start.reading?.top {
                    ReadingNote(note: note) { send(note.question) }
                        .rise(appeared, after: 0.08)
                        .transition(.mist)
                }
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
                    .rise(appeared, after: 0.1)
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
                    if start.reading?.top == nil, start.finished, let summary = start.suggestion {
                        Text(summary).font(.callout)
                    }
                }
                if !hasDraft {
                    VStack(spacing: 0) {
                        if !start.finished, start.reading?.top == nil, let question = start.suggestion {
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
                        .rise(appeared, after: 0.16)
                        .transition(AsymmetricTransition(insertion: Mist(rise: 40, scale: 0.92), removal: Mist(scale: 0.92).animation(.easeOut(duration: 0.18))))
                }
            }
            .onAppear { appeared = true }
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

/// O que o app notou do dia, com o número, e a pergunta que a pessoa faria ao ler. Um toque e a Conversa responde.
private struct ReadingNote: View {
    let note: DayReading.Note
    let ask: () -> Void

    var body: some View {
        Button(action: ask) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: symbol).font(.callout.weight(.semibold)).foregroundStyle(tint)
                        .frame(width: 22)
                    Text(.init(note.text)).font(.callout).foregroundStyle(.ink)
                        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                    Text(note.question).multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.footnote)
                }
                .font(.subheadline.weight(.semibold)).foregroundStyle(.leaf)
                .padding(.leading, 32)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white, in: .rect(cornerRadius: 22))
            .overlay(alignment: .leading) {
                Capsule().fill(tint).frame(width: 4).padding(.vertical, 16)
            }
            .contentShape(.rect(cornerRadius: 22))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(note.plainText)
        .accessibilityHint(note.question)
    }

    private var tint: Color {
        if note.tone == .good { return .leaf }
        return switch note.measure {
        case .water: .deepWater
        case .protein: .protein
        case .carbs: .carbs
        case .fat: .fat
        case .calories, .vitamins: .tomato
        }
    }

    private var symbol: String {
        if note.tone == .good { return "checkmark.circle.fill" }
        return switch note.measure {
        case .water: "drop.fill"
        case .protein: "fish.fill"
        case .carbs: "carrot.fill"
        case .fat: "drop.halffull"
        case .calories, .vitamins: "flame.fill"
        }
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

/// O ChatGPT presente sem ocupar a tela: as cores da comida girando devagar dentro de um círculo, com um brilho em volta
/// que respira e pulsa com a voz. É dela que nasce o ponto que pensa.
private struct Aura: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var breathing = false
    let listener: Listener?
    let link: Namespace.ID

    var body: some View {
        Swirl(speed: 0.8)
            .padding(5)
            .background(.white, in: .circle)
            .background {
                Swirl(speed: 0.5).blur(radius: 18).opacity(breathing ? 0.55 : 0.3).scaleEffect(breathing ? 1.9 : 1.5)
            }
            .shadow(color: .ink.opacity(0.12), radius: 8, y: 4)
            .modifier(Morph(link: link))
            .modifier(VoicePulse(listener: listener, waves: true))
            .accessibilityHidden(true)
            .onChange(of: reduceMotion, initial: true) {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { breathing = !reduceMotion }
            }
    }
}

private extension View {
    /// Entra subindo de leve, um pouco depois do anterior. Curto: a Conversa cresce do pedido já mostrando o que tem,
    /// e tudo assenta junto com ela, sem um cartão vazio esperando o conteúdo.
    func rise(_ appeared: Bool, after delay: Double) -> some View {
        opacity(appeared ? 1 : 0.6)
            .offset(y: appeared ? 0 : 10)
            .animation(.spring(duration: 0.36, bounce: 0.12).delay(delay * 0.5), value: appeared)
    }
}
