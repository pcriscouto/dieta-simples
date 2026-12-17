import ChatGPT
import DietApplication
import DietDomain
import DietExchange
import SwiftUI

/// Registra outra coisa no lugar do prato da dieta, ou uma comida fora do plano: um toque num prato conhecido ou escrever o
/// que foi. Com o ChatGPT ligado ao app, ele calcula o que foi escrito ou fotografado.
struct OtherMealView: View {
    @Environment(AppModel.self) private var model
    @Environment(ChatGPTSession.self) private var chatGPT
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var text: String
    @State private var kcal = ""
    @State private var size = Size.same
    @State private var dish = DishDraft()
    @State private var building: Building?
    @State private var photo: UIImage?
    @State private var calculator: DishCalculator
    @State private var isShowingAccount = false
    @FocusState private var isWriting: Bool
    @State private var listener = Listener()
    @State private var isListening = false
    @State private var voiceProblem: Listener.Failure?
    @State private var known: [MealOption] = []
    @State private var foods: [FoodPortion] = []
    /// `nil` numa comida fora do plano, que não tem com o que comparar.
    let entry: DayOverview.MealEntry?
    let adding: DayStop.Adding?
    let onTime: (Int) -> Void
    let onEat: (MealOption) -> Void

    /// No lugar do prato de uma refeição.
    init(entry: DayOverview.MealEntry, onEat: @escaping (MealOption) -> Void) {
        (self.entry, adding, onTime, self.onEat) = (entry, nil, { _ in }, onEat)
        _text = State(initialValue: "")
        _calculator = State(initialValue: DishCalculator())
    }

    /// Fora do plano. Continua de onde o cartão parou: o que foi dito, o cálculo ou o erro.
    init(adding: DayStop.Adding, calculator: DishCalculator, onTime: @escaping (Int) -> Void, onEat: @escaping (MealOption) -> Void) {
        (entry, self.adding, self.onTime, self.onEat) = (nil, adding, onTime, onEat)
        _text = State(initialValue: calculator.text)
        _photo = State(initialValue: calculator.photo)
        _calculator = State(initialValue: calculator)
    }

    /// O tamanho em relação ao prato da dieta: quem come fora raramente sabe as calorias.
    private enum Size: String, CaseIterable {
        case less = "Menos"
        case same = "Parecido"
        case more = "Mais"

        func kcal(planned: Int) -> Int {
            let factor = switch self { case .less: 0.5; case .same: 1.0; case .more: 1.5 }
            return Int((Double(max(planned, 100)) * factor / 10).rounded()) * 10
        }
    }

    /// O prato aberto para editar: um novo ou o calculado.
    private enum Building: Hashable { case new, estimate }

    private var name: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// `nil` enquanto não dá para saber: fora do plano, só com as calorias escritas.
    private var total: Int? { Int(kcal) ?? entry.map { size.kcal(planned: $0.option.kcal) } }
    private var request: DishCalculator.Request? { calculator.request }
    private var estimate: DishCalculator.Estimate? { calculator.estimate }
    private var problem: ChatGPTProblem? { calculator.problem }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if let problem { problemCard(problem).padding(.bottom, 16) }
                    if isListening { listening }
                    if let request { calculating(request) }
                    if estimate != nil { calculated.transition(.scale(scale: 0.92, anchor: .top).combined(with: .opacity)) }
                    // Com o ChatGPT, a comparação só entra quando ele não conseguiu calcular.
                    if !name.isEmpty, !chatGPT.isConnected || problem != nil { written.padding(.bottom, 20) }
                    let dishes = estimate == nil && request == nil && !isListening ? suggestions : []
                    if !dishes.isEmpty {
                        Text(name.isEmpty ? "Um toque já registra" : "Ou escolha um destes")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.muted)
                            .padding(.vertical, 8)
                    }
                    ForEach(dishes, id: \.slug) { dish in
                        Button { finish(dish) } label: { DishRow(dish: dish, showsAmount: true) }.buttonStyle(.plain)
                        Hairline()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(.white)
            .foregroundStyle(.ink)
            .navigationTitle("O que você comeu?")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 0) {
                    if let adding { TimeLine(moment: adding.moment, minutes: adding.minutes, latest: adding.latest, onPick: onTime).padding(.horizontal, 20).background(.white) }
                    if chatGPT.isConnected { askBar } else { searchBar }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { if chatGPT.isConnected, !isWriting, !isListening { bottomBar } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Fechar", systemImage: "xmark") { dismiss() } }
            }
            .navigationDestination(item: $building) { building in
                let dish = building == .new ? $dish : estimatedDish
                DishEditorView(dish: dish).toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Registrar") { if let option = dish.wrappedValue.option { finish(option) } }
                            .fontWeight(.semibold)
                            .buttonStyle(.glassProminent)
                            .disabled(dish.wrappedValue.option == nil)
                    }
                }
            }
        }
        .tint(.leaf)
        .animation(.snappy, value: request?.id)
        .animation(.snappy, value: isListening)
        .task(id: isListening) { if isListening { await LongWork.run(keepsScreenOn: true, listen) } }
        // Escolheu escrever.
        .onChange(of: isWriting) { if isWriting { isListening = false } }
        .voiceProblem($voiceProblem)
        .sheet(isPresented: $isShowingAccount) { ChatGPTSheet() }
        // No cartão de Hoje, o cálculo de uma comida fora do plano continua.
        .onDisappear { if entry != nil { calculator.forget() } }
        .onAppear {
            guard known.isEmpty else { return }
            var seen = Set([entry?.option.slug].compactMap(\.self))
            known = (model.diary.otherDishes() + (model.diet?.dishes ?? [])).filter { seen.insert($0.slug).inserted }
            foods = FoodCatalog.foods(of: model.diet, created: model.diary.createdFoods)
        }
    }

    private var searchBar: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("O que você comeu", text: $text, prompt: Text("Escreva: pizza, sanduíche…"))
                .accessibilityLabel("O que você comeu")
                .submitLabel(.done)
                .padding(.horizontal, 16)
                .frame(minHeight: 52)
                .background(.soft, in: .capsule)
            Button(action: build) {
                Label("Montar com alimentos", systemImage: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.leaf)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .background(.white)
    }

    // MARK: Com o ChatGPT

    /// O que foi comido, em texto, em foto ou nos dois, e o botão que calcula.
    private var askBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                if let photo { thumbnail(photo) }
                TextField("O que você comeu", text: $text, prompt: Text("Escreva: 1 pão com queijo e suco"), axis: .vertical)
                    .lineLimit(1...4)
                    .accessibilityLabel("O que você comeu")
                    .focused($isWriting)
                    .submitLabel(.done)
                    .onChange(of: text) { old, new in
                        // Num campo de várias linhas, "OK" escreve uma quebra de linha.
                        if new.contains(where: \.isNewline) {
                            text = new.split(whereSeparator: \.isNewline).joined(separator: " ")
                            isWriting = false
                        }
                        // Com outro texto, o cálculo que havia não vale mais.
                        if old.trimmingCharacters(in: .whitespacesAndNewlines) != name, request?.text != name { forget() }
                    }
                if request == nil, !isListening { MicButton(action: talk).padding(.trailing, -8) }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .frame(minHeight: 52)
            .background(.soft, in: .rect(cornerRadius: 22))
            .contentShape(.rect)
            .onTapGesture { isWriting = true }
            if request == nil, estimate == nil, !isListening {
                let isEmpty = name.isEmpty && photo == nil
                Button("Calcular com ChatGPT", action: ask)
                    .display(.title3)
                    .buttonStyle(.pill(.filled))
                    .disabled(isEmpty)
                    .opacity(isEmpty ? 0.4 : 1)
                HStack(spacing: 8) {
                    PlatePhotoButton(onPick: usePhoto)
                    Button(action: build) { Label("Alimentos", systemImage: "plus") }
                        .buttonStyle(.pill(.soft, height: 48))
                        .accessibilityLabel("Montar com alimentos")
                }
                .font(.callout.weight(.semibold))
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(.white)
    }

    private func thumbnail(_ image: UIImage) -> some View {
        Button {
            photo = nil
            forget()
        } label: {
            Image(uiImage: image).resizable().scaledToFill()
                .frame(width: 48, height: 48)
                .clipShape(.rect(cornerRadius: 12))
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "xmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, .ink)
                        .offset(x: 6, y: -6)
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Tirar a foto do prato")
    }

    private var bottomBar: some View {
        VStack(spacing: 0) {
            if let option = estimate?.dish.option {
                Button("Comi, \(Format.number(option.kcal)) kcal") { finish(option) }
                    .display(.title3)
                    .buttonStyle(.pill(.filled))
            }
            UsageLine { isShowingAccount = true }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .background(.white)
    }

    /// O prato ouve no mesmo lugar em que depois calcula.
    private var listening: some View {
        VStack(spacing: 12) {
            VoiceOrb(size: 190, level: listener.level, isPulsing: listener.state != .listening)
            Text(listener.state == .preparing ? "Preparando" : listener.text.isEmpty ? "Pode falar" : listener.text)
                .font(listener.text.isEmpty ? .body : .title3.weight(.semibold))
                .foregroundStyle(listener.text.isEmpty ? Color.muted : .ink)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 56)
                .contentTransition(.opacity)
                .animation(.smooth(duration: 0.2), value: listener.text)
            HStack(spacing: 10) {
                Button("Cancelar") { isListening = false }.buttonStyle(.pill(.soft))
                Button("Pronto") { listener.finish() }.buttonStyle(.pill(.filled)).disabled(listener.state != .listening)
            }
            .font(.body.weight(.semibold))
        }
        .transition(.scale(scale: 0.85).combined(with: .opacity))
    }

    private func talk() {
        isWriting = false
        isListening = true
    }

    /// A pessoa confere antes de registrar, então o que ela disse já segue para o cálculo.
    private func listen() async {
        defer { VoiceAudio.stop() }
        do {
            let heard = try await listener.listen()
            guard !Task.isCancelled else { return }
            isListening = false
            guard !heard.isEmpty else { return }
            text = name.isEmpty ? heard : "\(name), \(heard.lowercasedFirst)"
            ask(isSpoken: true)
        } catch {
            // Cancelou e talvez já tenha tocado de novo: a escuta nova não é desta tarefa.
            guard !Task.isCancelled else { return }
            isListening = false
            voiceProblem = error as? Listener.Failure
        }
    }

    private func calculating(_ request: DishCalculator.Request) -> some View {
        VStack(spacing: 20) {
            LivingPlate(words: DishProgress.words(of: request.text), photo: request.photo, foods: calculator.arriving)
                .frame(height: 310)
            Button("Cancelar") { forget() }
                .font(.body.weight(.semibold))
                .foregroundStyle(.leaf)
                .frame(minWidth: 120, minHeight: 44)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 36)
        .id(request.id)
        .transition(.scale(scale: 0.85).combined(with: .opacity))
    }

    @ViewBuilder private var calculated: some View {
        if let estimate {
            EstimateCard(dish: estimate.dish) { building = .estimate }
            VStack(alignment: .leading, spacing: 8) {
                if let entry { Text("No plano: \(Format.number(entry.option.kcal)) kcal, \(entry.option.macros.text).") }
                Text(source(of: estimate))
            }
            .font(.subheadline)
            .foregroundStyle(.muted)
            .padding(.horizontal, 4)
            .padding(.top, 14)
        }
    }

    /// De onde veio cada número, para a pessoa saber o que conferir.
    private func source(of estimate: DishCalculator.Estimate) -> String {
        let foods = estimate.dish.foods.map(\.portion.name)
        let guessed = foods.filter(estimate.estimated.contains)
        if guessed.isEmpty { return "O ChatGPT estimou as quantidades. As calorias vêm da tabela do app." }
        if guessed.count == foods.count { return "O ChatGPT estimou as quantidades e as calorias." }
        return "O ChatGPT estimou as quantidades e as calorias de \(guessed.map(\.lowercasedFirst).joinedInPortuguese). "
            + "As outras vêm da tabela do app."
    }

    private func problemCard(_ problem: ChatGPTProblem) -> some View {
        VStack(spacing: 8) {
            ProblemCard(problem: problem, background: .ground, onRetry: ask)
            // A sessão terminou no meio do caminho: dá para entrar de novo aqui mesmo.
            if !chatGPT.isConnected {
                ChatGPTButton { failure in calculator.problem = failure.map { failure in ChatGPTProblem(failure) } }.display(.title3)
            }
        }
    }

    private var estimatedDish: Binding<DishDraft> {
        Binding { estimate?.dish ?? DishDraft() } set: { calculator.estimate?.dish = $0 }
    }

    private func ask() { ask(isSpoken: false) }

    private func ask(isSpoken: Bool) {
        isWriting = false
        calculator.ask(name, photo: photo, isSpoken: isSpoken, foods: foods, settles: !reduceMotion, with: chatGPT)
    }

    private func usePhoto(_ data: Data) {
        Task {
            guard let image = await UIImage.reduced(from: data, maxPixels: 1536) else {
                calculator.problem = ChatGPTProblem("Não consegui abrir", ["Esta foto não abre. Escolha outra."])
                return
            }
            photo = image
            ask()
        }
    }

    private func forget() { calculator.forget() }

    // MARK: Sem o ChatGPT

    /// O que foi escrito, com as calorias por comparação ou pelo número.
    private var written: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let entry { comparison(entry) }
            HStack {
                Text(entry == nil ? "Calorias, se souber" : "Ou, se souber, as calorias").font(.subheadline)
                Spacer(minLength: 8)
                TextField("Calorias", text: $kcal, prompt: Text(entry.map { "\(size.kcal(planned: $0.option.kcal))" } ?? "kcal"))
                    .accessibilityLabel("Calorias")
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .display(.title3)
                    .frame(width: 92, height: 44)
                    .background(.white, in: .rect(cornerRadius: 14))
                    .onChange(of: kcal) { _, new in
                        let digits = String(new.filter { "0"..."9" ~= $0 }.prefix(4))
                        if digits != new { kcal = digits }
                    }
            }
            Button(total.map { "Comi, \(Format.number($0)) kcal" } ?? "Comi") {
                guard let total else { return }
                let title = name.uppercasedFirst
                finish(MealOption(name: title, items: [FoodPortion(name: title, amount: Amount("1 porção"), kcal: Double(total), proteinG: 0)]))
            }
            .display(.title3)
            .buttonStyle(.pill(.filled))
            .disabled(total == nil)
            .opacity(total == nil ? 0.4 : 1)
        }
        .padding(16)
        .background(.ground, in: .rect(cornerRadius: 22))
    }

    /// O tamanho em relação ao prato da dieta.
    private func comparison(_ entry: DayOverview.MealEntry) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Comparado a \(entry.option.name)").font(.subheadline.weight(.semibold))
            HStack(spacing: 4) {
                ForEach(Size.allCases, id: \.self) { item in
                    let isOn = item == size && kcal.isEmpty
                    Button(item.rawValue) {
                        size = item
                        kcal = ""
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.pill(isOn ? .filled : .plain, height: 46))
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(4)
            .background(.white, in: .capsule)
        }
    }

    /// Sem busca, os pratos conhecidos. Com busca, também os alimentos soltos, como uma banana.
    private var suggestions: [MealOption] {
        guard !name.isEmpty else { return known }
        let dishes = known.filter { $0.name.matches(search: name) }
        let names = Set(dishes.map(\.slug))
        return dishes
            + FoodCatalog.search(name, in: foods).filter { !names.contains($0.name.slug) }.prefix(8)
            .map { MealOption(name: $0.name, items: [$0]) }
    }

    private func build() {
        if dish.isBlank { dish.name = String(name.prefix(60)) }
        building = .new
    }

    private func finish(_ dish: MealOption) {
        onEat(dish)
        dismiss()
    }
}
