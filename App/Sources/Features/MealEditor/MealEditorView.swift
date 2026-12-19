import DietApplication
import DietDomain
import SwiftUI

/// O que abrir no editor: uma refeição de um cardápio e, se for o caso, já num dos pratos dela.
struct MealEditing: Identifiable {
    let plan: DayPlan
    var meal: Meal?
    var dish: Int?
    /// Os dias da semana do cardápio.
    var planDays: [Weekday] = Weekday.allCases
    /// As da dieta toda.
    var vitamins: [Vitamin] = []

    var id: String { "\(plan.id)-\(meal?.id ?? "nova")" }
}

/// Horário, nome e pratos de uma refeição. Nada muda até "Salvar".
struct MealEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(PhotoLibrary.self) private var photos
    @Environment(\.dismiss) private var dismiss
    @State private var state: MealEditorState
    @State private var path: [DishDraft.ID]
    @State private var sheet: DishSheet?
    @State private var isRemoving = false
    @State private var isDiscarding = false

    private enum DishSheet: String, Identifiable {
        case pick
        var id: Self { self }
    }

    init(_ editing: MealEditing, on weekday: Weekday) {
        let state = MealEditorState(editing.meal, in: editing.plan, on: weekday, planDays: editing.planDays, knownVitamins: editing.vitamins)
        _state = State(initialValue: state)
        _path = State(initialValue: editing.dish.map { [state.draft.dishes[$0].id] } ?? [])
    }

    private var plan: DayPlan { state.plan }
    private var draft: MealDraft { state.draft }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    time
                    days
                    if !state.knownVitamins.isEmpty { vitamins }
                    dishes
                    if state.hasChanges {
                        // Só aparece quando há o que salvar: diz o que o "Salvar" vai fazer com os dias que passaram.
                        Label("Vira a versão \(model.diary.versionNumber(changingOn: model.today)) a partir de hoje. Os dias anteriores não mudam.",
                              systemImage: "clock.arrow.circlepath")
                            .font(.subheadline)
                            .foregroundStyle(.muted)
                    }
                    if !draft.isNew {
                        Button("Excluir refeição", role: .destructive) { isRemoving = true }
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .confirmationDialog("Excluir \(state.original.name)?", isPresented: $isRemoving, titleVisibility: .visible) {
                                Button("Excluir de \(plan.name)", role: .destructive) {
                                    withAnimation {
                                        model.edit("excluiu refeição") { $0.remove(draft.id, from: plan.id, today: $1) }
                                    }
                                    dismiss()
                                }
                            } message: {
                                Text(state.removalNote(lost: model.preview { $0.remove(draft.id, from: plan.id, today: $1) }))
                            }
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background { Meadow() }
            .foregroundStyle(.ink)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar", systemImage: "xmark") { if state.hasChanges { isDiscarding = true } else { dismiss() } }
                        .confirmationDialog("Descartar as mudanças?", isPresented: $isDiscarding, titleVisibility: .visible) {
                            Button("Descartar", role: .destructive) { dismiss() }
                            Button("Continuar editando", role: .cancel) {}
                        }
                }
                saveButton
            }
            .navigationDestination(for: DishDraft.ID.self) { id in
                if let dish = binding(for: id) {
                    DishEditorView(dish: dish) {
                        path = []
                        withAnimation { state.draft.dishes.removeAll { $0.id == id } }
                    }
                    .toolbar { saveButton }
                }
            }
        }
        .tint(.leaf)
        .interactiveDismissDisabled(state.hasChanges)
        .sheet(item: $sheet) { _ in
            DishPickerView(dishes: state.otherDishes(in: model.diet)) { add(DishDraft($0)) } onCreate: {
                let dish = DishDraft()
                add(dish)
                path = [dish.id]
            }
        }
        .onChange(of: path) { _, path in
            // Um prato novo abandonado em branco não fica na lista.
            if path.isEmpty { state.draft.dishes.removeAll(where: \.isBlank) }
        }
    }

    private var saveButton: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button("Salvar", action: save)
                .fontWeight(.semibold)
                .buttonStyle(.glassProminent)
                .disabled(!state.canSave)
        }
    }

    // MARK: Partes

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(plan.name) · versão \(state.hasChanges ? model.diary.versionNumber(changingOn: model.today) : max(model.diary.dietVersions.count, 1))")
                .font(.subheadline.weight(.semibold)).foregroundStyle(.muted)
            HStack {
                TextField("Nome da refeição", text: $state.draft.name).dish(.largeTitle).submitLabel(.done)
                PencilMark()
            }
            if draft.isNew, !MealDraft.missingTypes(in: plan).isEmpty {
                FlowLayout {
                    ForEach(MealDraft.missingTypes(in: plan), id: \.self) { type in
                        Button(type.title) { withAnimation(.snappy) { state.draft.use(type) } }
                            .font(.subheadline.weight(.semibold))
                            .buttonStyle(.pill(draft.name == type.title ? .filled : .soft, height: 44, fullWidth: false))
                            .accessibilityAddTraits(draft.name == type.title ? .isSelected : [])
                    }
                }
                .padding(.top, 8)
            }
        }
    }

    private var time: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("Horário").display(.title3)
                Spacer()
                nudge("minus", "15 minutos mais cedo", by: -15)
                // A hora como no resto do app, "12h30". O seletor do iOS fica por cima, invisível: o toque o abre.
                Text(Format.time(draft.minutes))
                    .font(.system(.title2, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.leaf)
                    .contentTransition(.numericText(value: Double(draft.minutes)))
                    .animation(.snappy, value: draft.minutes)
                    .frame(minWidth: 84, minHeight: 44)
                    .overlay {
                        DatePicker("Horário", selection: date, displayedComponents: .hourAndMinute)
                            .labelsHidden()
                            // A hora é só um número do dia: sem fuso nem horário de verão, e sempre em 24 horas.
                            .environment(\.timeZone, .gmt)
                            .environment(\.locale, Locale(identifier: "pt_BR"))
                            .colorMultiply(.clear)
                            .opacity(0.02)
                    }
                nudge("plus", "15 minutos mais tarde", by: 15)
            }
            switch state.timeNote {
            case .taken(let text): Text(text).font(.subheadline.weight(.semibold))
            case .vitaminsFollow(let text):
                Label(text, systemImage: "pills.fill").font(.subheadline.weight(.semibold)).foregroundStyle(.leaf)
            case nil: EmptyView()
            }
        }
        .padding(16)
        .background(.white, in: .rect(cornerRadius: 22))
    }

    private func nudge(_ symbol: String, _ label: String, by minutes: Int) -> some View {
        Button { state.move(by: minutes) } label: {
            Image(systemName: symbol).font(.body.weight(.semibold)).frame(width: 44, height: 44).background(.soft, in: .circle)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }

    /// Só os dias do cardápio: nos outros, quem vale é outro cardápio.
    private var days: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Dias").display(.title3).accessibilityAddTraits(.isHeader)
            HStack(spacing: 6) {
                ForEach(state.planDays, id: \.self) { day in
                    let isOn = draft.days.contains(day)
                    Button { withAnimation(.snappy) { state.draft.toggle(day) } } label: {
                        Text(day.shortName)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(isOn ? .white : .ink)
                            .frame(width: 48, height: 44)
                            .background(isOn ? Color.leaf : .soft, in: .capsule)
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(day.name)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            Text(state.daysNote)
                .font(.subheadline.weight(draft.days.isDisjoint(with: state.planDays) ? .semibold : .regular))
                .foregroundStyle(draft.days.isDisjoint(with: state.planDays) ? Color.ink : .muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: .rect(cornerRadius: 22))
    }

    /// Só neste cardápio: a que sai dele continua nos outros.
    private var vitamins: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Vitaminas").display(.title3).accessibilityAddTraits(.isHeader)
            FlowLayout {
                ForEach(state.knownVitamins, id: \.slug) { vitamin in
                    let isOn = state.vitaminSlugs.contains(vitamin.slug)
                    Button { withAnimation(.snappy) { state.toggle(vitamin: vitamin.slug) } } label: {
                        Text(vitamin.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isOn ? .white : Color.beet)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .background { Capsule().fill(isOn ? Color.beet : .white) }
                            .overlay { Capsule().strokeBorder(Color.beet, lineWidth: 1.5) }
                            .contentShape(.capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(vitamin.name)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            Text("Vale só em \(plan.name.lowercasedFirst).").font(.subheadline).foregroundStyle(.muted)
        }
        .padding(16)
        .background(.white, in: .rect(cornerRadius: 22))
    }

    /// Os pratos em grade, como no Plano: o toque abre o prato, a estrela escolhe o que Hoje mostra primeiro e o × tira.
    private var dishes: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pratos").display(.title3).accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 12, alignment: .top)], spacing: 16) {
                ForEach(draft.dishes) { dish in
                    DishTile(dish: dish, isPreferred: draft.dishes.count > 1 && draft.isPreferred(dish))
                        .overlay(alignment: .topLeading) { if draft.dishes.count > 1 { preference(dish) } }
                        .overlay(alignment: .topTrailing) { if draft.dishes.count > 1 { removal(dish) } }
                }
                Button { sheet = .pick } label: {
                    VStack(spacing: 8) {
                        Image(systemName: "plus").font(.title2.weight(.semibold)).foregroundStyle(.leaf)
                            .frame(width: 84, height: 84)
                            .overlay { Circle().strokeBorder(Color.leaf.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])) }
                        Text("Adicionar prato").font(.subheadline.weight(.semibold)).foregroundStyle(.leaf).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            .padding(16)
            .background(.white, in: .rect(cornerRadius: 22))
            Text(state.balance).font(.subheadline).foregroundStyle(.muted)
        }
    }

    /// O padrão é o prato que Hoje mostra primeiro.
    private func preference(_ dish: DishDraft) -> some View {
        let isOn = draft.isPreferred(dish)
        return Button { withAnimation(.snappy) { state.draft.prefer(dish.id) } } label: {
            Image(systemName: isOn ? "star.fill" : "star")
                .font(.footnote.weight(.bold))
                .foregroundStyle(isOn ? .white : Color.muted)
                .frame(width: 28, height: 28)
                .background(isOn ? Color.leaf : .white, in: .circle)
                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .offset(x: -6, y: -10)
        .accessibilityLabel(isOn ? "Padrão" : "Usar \(dish.title) como padrão")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func removal(_ dish: DishDraft) -> some View {
        Button { withAnimation(.snappy) { state.draft.dishes.removeAll { $0.id == dish.id } } } label: {
            Image(systemName: "xmark")
                .font(.caption.weight(.bold))
                .foregroundStyle(.muted)
                .frame(width: 28, height: 28)
                .background(.white, in: .circle)
                .shadow(color: .black.opacity(0.12), radius: 2, y: 1)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .offset(x: 6, y: -10)
        .accessibilityLabel("Tirar \(dish.title)")
    }

    // MARK: Contas

    private var date: Binding<Date> {
        Binding {
            Date(timeIntervalSinceReferenceDate: Double(draft.minutes * 60))
        } set: {
            state.draft.minutes = Int($0.timeIntervalSinceReferenceDate / 60) % (24 * 60)
        }
    }

    // MARK: Ações

    /// Um prato pode sair da lista enquanto a tela dele ainda está se despedindo.
    private func binding(for id: DishDraft.ID) -> Binding<DishDraft>? {
        guard let last = draft.dishes.first(where: { $0.id == id }) else { return nil }
        return Binding {
            draft.dishes.first { $0.id == id } ?? last
        } set: { dish in
            if let index = draft.dishes.firstIndex(where: { $0.id == id }) { state.draft.dishes[index] = dish }
        }
    }

    private func add(_ dish: DishDraft) { withAnimation { state.draft.dishes.append(dish) } }

    private func save() {
        guard state.canSave, let meal = draft.meal else { return }
        let changed = state.changedDishes
        withAnimation { model.edit("salvou refeição") { [vitamins = state.changedVitamins] in $0.save(meal, in: plan.id, vitamins: vitamins, today: $1) } }
        Task { [photos] in
            for (old, new) in changed { await photos.carry(from: old, to: new) }
        }
        dismiss()
    }
}

extension PhotoLibrary {
    /// A foto é do nome do prato: quando o nome muda, ela vai junto.
    fileprivate func carry(from old: MealOption, to new: MealOption) async {
        guard old.slug != new.slug, image(of: new) == nil else { return }
        let content: Data? =
            switch image(of: old) {
            case .file(let url): try? Data(contentsOf: url)
            case .bundled(let name): UIImage(named: name)?.jpegData(compressionQuality: 0.95)
            case nil: nil
            }
        if let content { try? await set(content, for: new) }
    }
}

/// Um prato da refeição: a foto, o nome e as calorias. Abre o prato.
private struct DishTile: View {
    let dish: DishDraft
    var isPreferred = false

    var body: some View {
        NavigationLink(value: dish.id) {
            VStack(spacing: 6) {
                // Sem salvar, a foto ainda é a do nome antigo.
                Plate(dish: dish.original ?? MealOption(name: dish.title, items: [])).frame(width: 84, height: 84)
                    .overlay { if isPreferred { Circle().strokeBorder(Color.leaf, lineWidth: 2.5).padding(-4) } }
                Text(dish.title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.center).lineLimit(3)
                Text(dish.option.map { "\(Format.number($0.kcal)) kcal" } ?? "Sem alimentos")
                    .font(.caption)
                    .foregroundStyle(.muted)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isPreferred ? "Padrão" : "")
    }
}
