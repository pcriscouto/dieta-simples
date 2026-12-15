import ChatGPT
import DietApplication
import DietDomain
import DietExchange
import SwiftUI

/// Registra outra coisa no lugar do prato da dieta: um toque num prato conhecido ou escrever o que foi. Com o ChatGPT
/// ligado ao app, ele calcula o que foi escrito ou fotografado.
struct OtherMealView: View {
    @Environment(AppModel.self) private var model
    @Environment(ChatGPTSession.self) private var chatGPT
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var text = ""
    @State private var kcal = ""
    @State private var size = Size.same
    @State private var dish = DishDraft()
    @State private var building: Building?
    @State private var photo: UIImage?
    @State private var request: Request?
    /// Os alimentos que já chegaram do cálculo em andamento.
    @State private var arriving: [FoodPortion] = []
    @State private var estimate: Estimate?
    @State private var problem: ChatGPTProblem?
    @State private var isShowingAccount = false
    @FocusState private var isWriting: Bool
    @State private var listener = Listener()
    @State private var isListening = false
    @State private var voiceProblem: Listener.Failure?
    @State private var known: [MealOption] = []
    @State private var foods: [FoodPortion] = []
    let entry: DayOverview.MealEntry
    let onEat: (MealOption) -> Void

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

    /// Um pedido em andamento ao ChatGPT.
    private struct Request: Identifiable {
        let id = UUID()
        let text: String
        let photo: UIImage?
        let isSpoken: Bool
    }

    /// O prato que o ChatGPT calculou, que a pessoa ainda pode ajustar.
    private struct Estimate {
        var dish: DishDraft
        var estimated: [String]
    }

    /// O prato aberto para editar: um novo ou o calculado.
    private enum Building: Hashable { case new, estimate }

    private var name: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var total: Int { Int(kcal) ?? size.kcal(planned: entry.option.kcal) }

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
            .safeAreaInset(edge: .top, spacing: 0) { if chatGPT.isConnected { askBar } else { searchBar } }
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
        .task(id: request?.id) { await LongWork.run(calculate) }
        .animation(.snappy, value: isListening)
        .task(id: isListening) { if isListening { await LongWork.run(keepsScreenOn: true, listen) } }
        // Escolheu escrever.
        .onChange(of: isWriting) { if isWriting { isListening = false } }
        .voiceProblem($voiceProblem)
        .sheet(isPresented: $isShowingAccount) { ChatGPTSheet() }
        .onAppear {
            guard known.isEmpty else { return }
            var seen: Set = [entry.option.slug]
            known = (model.diary.otherDishes() + (model.diet?.dishes ?? [])).filter { seen.insert($0.slug).inserted }
            foods = FoodCatalog.foods(of: model.diet, created: model.diary.createdFoods)
        }
    }

    private var searchBar: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("O que você comeu", text: $text, prompt: Text("Escreva: pizza, sanduíche…"))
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

    private func calculating(_ request: Request) -> some View {
        VStack(spacing: 20) {
            LivingPlate(words: DishProgress.words(of: request.text), photo: request.photo, foods: arriving)
                .frame(height: 310)
            Button("Cancelar") { self.request = nil }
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
                Text("No plano: \(Format.number(entry.option.kcal)) kcal, \(entry.option.macros.text).")
                Text(source(of: estimate))
            }
            .font(.subheadline)
            .foregroundStyle(.muted)
            .padding(.horizontal, 4)
            .padding(.top, 14)
        }
    }

    /// De onde veio cada número, para a pessoa saber o que conferir.
    private func source(of estimate: Estimate) -> String {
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
                ChatGPTButton { failure in self.problem = failure.map { failure in ChatGPTProblem(failure) } }.display(.title3)
            }
        }
    }

    private var estimatedDish: Binding<DishDraft> {
        Binding { estimate?.dish ?? DishDraft() } set: { estimate?.dish = $0 }
    }

    private func ask() { ask(isSpoken: false) }

    private func ask(isSpoken: Bool) {
        isWriting = false
        forget()
        request = Request(text: name, photo: photo, isSpoken: isSpoken)
    }

    private func usePhoto(_ data: Data) {
        Task {
            guard let image = await UIImage.reduced(from: data, maxPixels: 1536) else {
                problem = ChatGPTProblem("Não consegui abrir", ["Esta foto não abre. Escolha outra."])
                return
            }
            photo = image
            ask()
        }
    }

    private func forget() { (request, estimate, problem, arriving) = (nil, nil, nil, []) }

    private func calculate() async {
        guard let request else { return }
        var input: [ChatGPTInput] = []
        // A foto foi refeita ao abrir: não leva o local nem a data.
        if let data = request.photo?.jpegData(compressionQuality: 0.8) { input.append(.jpeg(data)) }
        input.append(.text(request.text.isEmpty ? "Foi isto que eu comi." : request.text))
        do {
            let instructions = DishEstimate.request(own: foods) + (request.isSpoken ? VoicePrompt.note : "")
            let answer = try await chatGPT.respond(instructions: instructions, input: input) { text in
                let read = DishProgress.foods(in: text, own: foods)
                if !Task.isCancelled, read.count != arriving.count { arriving = read }
            }
            guard !Task.isCancelled else { return }
            let result = try DishEstimate(answer, own: foods)
            await settle(result.dish.items)
            guard !Task.isCancelled else { return }
            estimate = Estimate(dish: DishDraft(result.dish), estimated: result.estimated)
        } catch {
            guard !Task.isCancelled else { return }
            problem = ChatGPTProblem(error)
        }
        self.request = nil
    }

    /// Deixa o último alimento pousar e a conta terminar de subir antes de trocar o prato pelo resultado.
    private func settle(_ items: [FoodPortion]) async {
        let missing = items.count - arriving.count
        arriving = items
        guard !reduceMotion else { return }
        try? await Task.sleep(for: LivingPlate.beat * min(max(missing, 0), 6) + .milliseconds(900))
    }

    // MARK: Sem o ChatGPT

    /// O que foi escrito, com as calorias por comparação ou pelo número.
    private var written: some View {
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
            HStack {
                Text("Ou, se souber, as calorias").font(.subheadline)
                Spacer(minLength: 8)
                TextField("Calorias", text: $kcal, prompt: Text("\(size.kcal(planned: entry.option.kcal))"))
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
            Button("Comi, \(Format.number(total)) kcal") {
                let title = name.uppercasedFirst
                finish(MealOption(name: title, items: [FoodPortion(name: title, amount: Amount("1 porção"), kcal: Double(total), proteinG: 0)]))
            }
            .display(.title3)
            .buttonStyle(.pill(.filled))
        }
        .padding(16)
        .background(.ground, in: .rect(cornerRadius: 22))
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
