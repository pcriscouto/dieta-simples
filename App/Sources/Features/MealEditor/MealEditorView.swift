import DietApplication
import DietDomain
import SwiftUI

/// O que abrir no editor: uma refeição de um cardápio e, se for o caso, já num dos pratos dela.
struct MealEditing: Identifiable {
    let plan: DayPlan
    var meal: Meal?
    var dish: Int?

    var id: String { "\(plan.id)-\(meal?.id ?? "nova")" }
}

/// Horário, nome e pratos de uma refeição. Nada muda até "Salvar".
struct MealEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(PhotoLibrary.self) private var photos
    @Environment(\.dismiss) private var dismiss
    @State private var draft: MealDraft
    @State private var path: [DishDraft.ID]
    @State private var sheet: DishSheet?
    @State private var isRemoving = false
    @State private var isDiscarding = false
    private let plan: DayPlan
    private let weekday: Weekday
    private let original: MealDraft

    private enum DishSheet: String, Identifiable {
        case pick
        var id: Self { self }
    }

    init(_ editing: MealEditing, on weekday: Weekday) {
        let draft = editing.meal.map { MealDraft($0) } ?? MealDraft(newIn: editing.plan)
        _draft = State(initialValue: draft)
        _path = State(initialValue: editing.dish.map { [draft.dishes[$0].id] } ?? [])
        plan = editing.plan
        self.weekday = weekday
        original = draft
    }

    private var hasChanges: Bool { draft != original }
    private var problem: MealDraft.Problem? { draft.problem(in: plan) }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    header
                    time
                    dishes
                    if !draft.isNew {
                        Button("Excluir refeição", role: .destructive) { isRemoving = true }
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .confirmationDialog("Excluir \(original.name)?", isPresented: $isRemoving, titleVisibility: .visible) {
                                Button("Excluir de \(plan.name)", role: .destructive) {
                                    withAnimation { model.remove(draft.id, from: plan.id) }
                                    dismiss()
                                }
                            } message: {
                                Text(removalNote)
                            }
                    }
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.ground)
            .foregroundStyle(.ink)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar", systemImage: "xmark") { if hasChanges { isDiscarding = true } else { dismiss() } }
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
                        withAnimation { draft.dishes.removeAll { $0.id == id } }
                    }
                    .toolbar { saveButton }
                }
            }
        }
        .tint(.leaf)
        .interactiveDismissDisabled(hasChanges)
        .sheet(item: $sheet) { _ in
            DishPickerView(dishes: otherDishes) { add(DishDraft($0)) } onCreate: {
                let dish = DishDraft()
                add(dish)
                path = [dish.id]
            }
        }
        .onChange(of: path) { _, path in
            // Um prato novo abandonado em branco não fica na lista.
            if path.isEmpty { draft.dishes.removeAll(where: \.isBlank) }
        }
    }

    private var removalNote: String {
        let lost = model.diary.marksLost(on: model.today) { $0.remove(draft.id, from: plan.id, today: model.today) }
        return "Os outros cardápios, as vitaminas e os dias anteriores continuam iguais."
            + (lost.isEmpty ? "" : " Você já marcou \(lost.joinedInPortuguese) hoje: as calorias continuam na conta.")
    }

    private var saveButton: some ToolbarContent {
        ToolbarItem(placement: .confirmationAction) {
            Button("Salvar", action: save)
                .fontWeight(.semibold)
                .buttonStyle(.glassProminent)
                .disabled(problem != nil || !hasChanges)
        }
    }

    // MARK: Partes

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(plan.name, systemImage: plan.symbol).font(.subheadline.weight(.semibold)).foregroundStyle(.leaf)
            HStack {
                TextField("Nome da refeição", text: $draft.name).display(.largeTitle).submitLabel(.done)
                PencilMark()
            }
            if draft.isNew, !MealDraft.missingTypes(in: plan).isEmpty {
                FlowLayout {
                    ForEach(MealDraft.missingTypes(in: plan), id: \.self) { type in
                        Button(type.title) { withAnimation(.snappy) { draft.use(type) } }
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
                DatePicker("Horário", selection: date, displayedComponents: .hourAndMinute)
                    .labelsHidden()
                    // A hora é só um número do dia: sem fuso nem horário de verão, e sempre em 24 horas.
                    .environment(\.timeZone, .gmt)
                    .environment(\.locale, Locale(identifier: "pt_BR"))
                nudge("plus", "15 minutos mais tarde", by: 15)
            }
            if case .timeTaken(let name) = problem {
                Text("\(name) já está às \(Format.time(draft.minutes)). Escolha outro horário.")
                    .font(.subheadline.weight(.semibold))
            } else if draft.minutes != original.minutes, !vitamins.isEmpty {
                Label("\(vitamins.joinedInPortuguese) \(vitamins.count == 1 ? "vai" : "vão") junto.", systemImage: "pills.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.leaf)
            }
        }
        .padding(16)
        .background(.white, in: .rect(cornerRadius: 22))
    }

    private func nudge(_ symbol: String, _ label: String, by minutes: Int) -> some View {
        Button { draft.minutes = min(max(draft.minutes + minutes, 0), 24 * 60 - 1) } label: {
            Image(systemName: symbol).font(.body.weight(.semibold)).frame(width: 44, height: 44).background(.soft, in: .circle)
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(label)
    }

    private var dishes: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Pratos").display(.title3).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(draft.dishes) { dish in
                    NavigationLink(value: dish.id) { DishLine(dish: dish) }.buttonStyle(.plain)
                    Hairline()
                }
                Button { sheet = .pick } label: {
                    Label("Adicionar prato", systemImage: "plus")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.leaf)
                        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .background(.white, in: .rect(cornerRadius: 22))
            Text(balance).font(.subheadline).foregroundStyle(.muted)
        }
    }

    // MARK: Contas

    private var date: Binding<Date> {
        Binding {
            Date(timeIntervalSinceReferenceDate: Double(draft.minutes * 60))
        } set: {
            draft.minutes = Int($0.timeIntervalSinceReferenceDate / 60) % (24 * 60)
        }
    }

    private var vitamins: [String] {
        guard let meal = plan.meals.first(where: { $0.id == draft.id }) else { return [] }
        var seen = Set<String>()
        return plan.timedVitamins(with: meal).filter { seen.insert($0.slug).inserted }.map(\.name)
    }

    /// Como o dia fica com esta refeição.
    private var balance: String {
        var changed = plan
        changed.meals.removeAll { $0.id == draft.id }
        if let meal = draft.meal { changed.meals.append(meal) }
        let total = "O dia fica com \(Format.number(changed.kcalPlanned(on: weekday))) kcal"
        return plan.targetKcal.map { "\(total). A meta é \(Format.number($0))." } ?? total + "."
    }

    private var otherDishes: [MealOption] {
        let here = Set(draft.dishes.map(\.title.slug))
        return (model.diet?.dishes ?? []).filter { !here.contains($0.slug) }
    }

    // MARK: Ações

    /// Um prato pode sair da lista enquanto a tela dele ainda está se despedindo.
    private func binding(for id: DishDraft.ID) -> Binding<DishDraft>? {
        guard let last = draft.dishes.first(where: { $0.id == id }) else { return nil }
        return Binding {
            draft.dishes.first { $0.id == id } ?? last
        } set: { dish in
            if let index = draft.dishes.firstIndex(where: { $0.id == id }) { draft.dishes[index] = dish }
        }
    }

    private func add(_ dish: DishDraft) { withAnimation { draft.dishes.append(dish) } }

    private func save() {
        guard problem == nil, let meal = draft.meal else { return }
        let renamed = draft.dishes.compactMap { dish in dish.original.flatMap { old in dish.option.map { (old, $0) } } }
        withAnimation { model.save(meal, in: plan.id) }
        Task { [photos] in
            for (old, new) in renamed { await photos.carry(from: old, to: new) }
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

private struct DishLine: View {
    let dish: DishDraft

    var body: some View {
        HStack(spacing: 14) {
            // Sem salvar, a foto ainda é a do nome antigo.
            Plate(dish: dish.original ?? MealOption(name: dish.title, items: [])).frame(width: 56)
            VStack(alignment: .leading, spacing: 2) {
                Text(dish.title).font(.body.weight(.semibold)).multilineTextAlignment(.leading)
                Text(dish.option.map { "\(Format.number($0.kcal)) kcal" } ?? "Falta adicionar os alimentos")
                    .font(.subheadline)
                    .foregroundStyle(.muted)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.muted)
        }
        .padding(.vertical, 10)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
