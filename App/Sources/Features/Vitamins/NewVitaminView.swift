import DietDomain
import SwiftUI

struct NewVitaminView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var dose = ""
    @State private var picked: Int?
    @FocusState private var focus: Field?
    /// As refeições da dieta.
    let times: [Diet.VitaminTime]
    let onAdd: (_ name: String, _ dose: String, _ moment: Vitamin.Moment) -> Void

    private enum Field { case name, dose }

    /// Sem escolha, o café da manhã ou, sem ele, a primeira do dia.
    private var selection: Int { picked ?? times.firstIndex { $0.moment == .meal(.breakfast) } ?? 0 }
    private var cleanName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var cleanDose: String { dose.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        FittedSheet {
            VStack(alignment: .leading, spacing: 16) {
                Text("Nova vitamina").display(.title2)
                LabeledField(title: "Nome", prompt: "Magnésio", text: $name)
                    .focused($focus, equals: .name)
                    .submitLabel(.next)
                    .onSubmit { focus = .dose }
                LabeledField(title: "Dose", prompt: "1 cápsula", text: $dose)
                    .focused($focus, equals: .dose)
                    .submitLabel(.done)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Tomar com").font(.subheadline.weight(.semibold))
                    mealPicker
                }
                Button("Adicionar") {
                    let moment = times.indices.contains(selection) ? times[selection].moment : .meal(.breakfast)
                    withAnimation { onAdd(cleanName, cleanDose.isEmpty ? "1 dose" : cleanDose, moment) }
                    dismiss()
                }
                .display(.title3)
                .buttonStyle(.pill(.filled))
                .disabled(cleanName.isEmpty)
                .opacity(cleanName.isEmpty ? 0.4 : 1)
            }
        }
        .onAppear { focus = .name }
    }

    private var mealPicker: some View {
        FlowLayout {
            ForEach(Array(times.enumerated()), id: \.offset) { index, time in
                let isOn = index == selection
                Button(time.title) { picked = index }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.pill(isOn ? .filled : .soft, height: 44, fullWidth: false))
                    .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}
