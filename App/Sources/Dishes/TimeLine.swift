import SwiftUI

/// A hora de uma comida fora do plano: "Agora" e o horário, que um toque muda.
struct TimeLine: View {
    let moment: String
    let minutes: Int
    let latest: Int
    let onPick: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(moment)
                .font(.callout.weight(.semibold))
                .foregroundStyle(.leaf)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .contentTransition(.opacity)
            TimePicker(minutes: minutes, latest: latest, onPick: onPick)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 36)
    }
}

/// Um horário do dia. Não passa de `latest`: ninguém comeu mais tarde do que agora.
struct TimePicker: View {
    let minutes: Int
    let latest: Int
    let onPick: (Int) -> Void

    var body: some View {
        let start = Date(timeIntervalSince1970: 0)
        let date = Binding {
            start.addingTimeInterval(Double(minutes) * 60)
        } set: {
            onPick(Int($0.timeIntervalSince(start) / 60))
        }
        DatePicker(
            "Horário", selection: date, in: start...start.addingTimeInterval(Double(max(latest, minutes)) * 60), displayedComponents: .hourAndMinute
        )
        .labelsHidden()
        // A hora é só um número do dia: sem fuso nem horário de verão, e sempre em 24 horas.
        .environment(\.timeZone, .gmt)
        .environment(\.locale, Locale(identifier: "pt_BR"))
        .tint(.leaf)
    }
}
