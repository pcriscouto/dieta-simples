import DietDomain
import SwiftUI

/// Montar do zero: seis perguntas do próprio app, que viram um pedido só.
struct CreateStep: View {
    @State private var answers: [String] = []
    @State private var text = ""
    @State private var attachment: Conversation.Attachment?
    @State private var position = ScrollPosition()
    @FocusState private var isWriting: Bool
    /// As perguntas com as respostas.
    let onDone: (String) -> Void

    private enum Question: String, CaseIterable {
        case goal = "Qual é o seu objetivo?"
        case person = "Sexo, idade, altura e peso?"
        case training = "Quando você treina?"
        case sleep = "Que horas você acorda e dorme?"
        case food = "O que não pode entrar, e do que você gosta?"
        case health = "Toma vitamina, suplemento ou remédio? Tem alguma condição de saúde?"
    }

    private var question: Question? { Question.allCases.indices.contains(answers.count) ? Question.allCases[answers.count] : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            progress.padding(.horizontal, 24).padding(.bottom, 12)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Vamos montar\nsua dieta").display(.largeTitle).accessibilityAddTraits(.isHeader).padding(.horizontal, 4)
                    ForEach(Array(answers.enumerated()), id: \.offset) { index, answer in
                        Text(Question.allCases[index].rawValue).padding(.horizontal, 4)
                        Text(answer).modifier(Bubble()).frame(maxWidth: .infinity, alignment: .trailing).padding(.leading, 60)
                    }
                    if let question { card(question).id(question) }
                    if !answers.isEmpty {
                        Button("Voltar uma pergunta", systemImage: "arrow.uturn.backward") { withAnimation { _ = answers.removeLast() } }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.leaf)
                            .buttonStyle(.plain)
                            .frame(minHeight: 44)
                            .padding(.horizontal, 4)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .scrollPosition($position)
            .defaultScrollAnchor(.bottom, for: .sizeChanges)
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .task(id: answers.count) {
                // Só depois de a fala nova ocupar o lugar dela: antes, o fim ainda é o antigo.
                guard !answers.isEmpty, (try? await Task.sleep(for: .milliseconds(400))) != nil else { return }
                withAnimation { position.scrollTo(edge: .bottom) }
            }
            ChatComposer(
                text: $text, attachment: $attachment, prompt: "Ou escreva do seu jeito", canAttach: false, isAnswering: false,
                isWriting: $isWriting, onSend: { reply(text) }, onStop: {}
            )
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
    }

    private var progress: some View {
        HStack(spacing: 5) {
            ForEach(0..<Question.allCases.count, id: \.self) { index in
                Capsule().fill(index <= answers.count ? Color.leaf : .line).frame(height: 5)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Pergunta \(min(answers.count + 1, Question.allCases.count)) de \(Question.allCases.count)")
    }

    private func card(_ question: Question) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(question.rawValue).display(.title3).accessibilityAddTraits(.isHeader)
            switch question {
            case .goal: choices("Perder gordura", "Ganhar massa", "Manter o peso")
            case .person: PersonFields(onAnswer: reply)
            case .training: TrainingFields(onAnswer: reply)
            case .sleep: SleepFields(onAnswer: reply)
            case .food: hint("Exemplo: sem leite, gosto de ovo, comida rápida e barata.", choice: "Como de tudo")
            case .health: hint("Exemplo: creatina 5 g por dia, pressão alta.", choice: "Nada disso")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.white, in: .rect(cornerRadius: 22))
    }

    private func choices(_ names: String...) -> some View {
        VStack(spacing: 8) {
            ForEach(names, id: \.self) { name in
                Button(name) { reply(name) }.font(.body.weight(.semibold)).buttonStyle(.pill(.soft, height: 50))
            }
        }
    }

    private func hint(_ example: String, choice: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Escreva abaixo. \(example)").font(.subheadline).foregroundStyle(.muted)
            choices(choice)
        }
    }

    private func reply(_ answer: String) {
        let answer = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !answer.isEmpty, question != nil else { return }
        text = ""
        isWriting = false
        withAnimation { answers.append(answer) }
        guard answers.count == Question.allCases.count else { return }
        onDone(zip(Question.allCases, answers).map { "\($0.rawValue)\n\($1)" }.joined(separator: "\n\n"))
    }
}

private struct ContinueButton: View {
    let isReady: Bool
    let action: () -> Void

    var body: some View {
        Button("Continuar", action: action)
            .display(.headline).buttonStyle(.pill(.filled, height: 50)).disabled(!isReady).opacity(isReady ? 1 : 0.4)
    }
}

/// Poucas opções lado a lado, com uma escolhida.
private struct Segments: View {
    let names: [String]
    @Binding var selection: String

    var body: some View {
        HStack(spacing: 4) {
            ForEach(names, id: \.self) { name in
                Button(name) { selection = name }
                    .buttonStyle(.pill(name == selection ? .filled : .plain, height: 46))
                    .minimumScaleFactor(0.8)
                    .accessibilityAddTraits(name == selection ? .isSelected : [])
            }
        }
        .font(.subheadline.weight(.semibold))
        .padding(4)
        .background(.ground, in: .capsule)
    }
}

private struct PersonFields: View {
    @State private var sex = ""
    @State private var age = ""
    @State private var height = ""
    @State private var weight = ""
    let onAnswer: (String) -> Void

    private var isReady: Bool {
        !sex.isEmpty && (10...110).contains(Int(age) ?? 0) && (100...230).contains(Int(height) ?? 0) && (25...350).contains(Int(weight) ?? 0)
    }

    var body: some View {
        Segments(names: ["Homem", "Mulher"], selection: $sex)
        HStack(spacing: 8) {
            field("Idade", "anos", $age)
            field("Altura", "cm", $height)
            field("Peso", "kg", $weight)
        }
        ContinueButton(isReady: isReady) { onAnswer("\(sex), \(age) anos, \(height) cm, \(weight) kg") }
    }

    private func field(_ title: String, _ unit: String, _ value: Binding<String>) -> some View {
        VStack(spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold)).accessibilityHidden(true)
            TextField(title, text: value, prompt: Text(unit))
                .accessibilityLabel("\(title), em \(unit)")
                .keyboardType(.numberPad)
                .multilineTextAlignment(.center)
                .display(.title3)
                .frame(height: 50)
                .background(.ground, in: .rect(cornerRadius: 14))
                .onChange(of: value.wrappedValue) { _, new in
                    let digits = String(new.filter { "0"..."9" ~= $0 }.prefix(3))
                    if digits != new { value.wrappedValue = digits }
                }
        }
    }
}

private struct TrainingFields: View {
    @State private var days: Set<Weekday> = []
    @State private var time = ""
    let onAnswer: (String) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Weekday.allCases, id: \.self) { day in
                let isOn = days.contains(day)
                Button(String(day.name.prefix(1))) { if isOn { days.remove(day) } else { days.insert(day) } }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isOn ? .white : .ink)
                    .frame(width: 42, height: 42)
                    .background(isOn ? Color.leaf : .ground, in: .circle)
                    .buttonStyle(.plain)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityLabel(day.name)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        Segments(names: ["Manhã", "Tarde", "Noite", "Varia"], selection: $time)
        ContinueButton(isReady: !days.isEmpty && !time.isEmpty) {
            let part = ["Manhã": "de manhã", "Tarde": "à tarde", "Noite": "à noite"][time] ?? "em horários que variam"
            onAnswer("\(Format.days(days.sorted()).uppercasedFirst), \(part)")
        }
        Button("Não treino") { onAnswer("Não treino") }.font(.body.weight(.semibold)).buttonStyle(.pill(.soft, height: 50))
    }
}

private struct SleepFields: View {
    @State private var wake = Self.time(7)
    @State private var sleep = Self.time(23)
    let onAnswer: (String) -> Void

    private static func time(_ hour: Int) -> Date { Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now) ?? .now }

    var body: some View {
        DatePicker("Acordo", selection: $wake, displayedComponents: .hourAndMinute).frame(minHeight: 44)
        DatePicker("Durmo", selection: $sleep, displayedComponents: .hourAndMinute).frame(minHeight: 44)
        ContinueButton(isReady: true) { onAnswer("Acordo às \(text(wake)) e durmo às \(text(sleep))") }
    }

    private func text(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        return Format.time((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    }
}
