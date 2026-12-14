import DietDomain
import DietGlance
import SwiftUI
import WidgetKit

/// As vitaminas da vez, cada uma numa cápsula que se esvazia com o toque.
struct CapsulesWidget: Widget {
    var body: some WidgetConfiguration {
        DietWidget(
            kind: "capsulas", name: "Vitaminas", about: "As da próxima refeição. Toque em cada uma quando tomar.",
            families: [.systemSmall]
        ) { moment in
            Canvas(light: moment.light) { _ in Capsules(moment: moment) }
        }
    }
}

private struct Capsules: View {
    @Environment(\.look) private var look
    let moment: Moment

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                if let group = moment.doses {
                    ViewThatFits(in: .horizontal) {
                        if let meal = group.meal { Text("\(meal), \(Format.time(group.minutes))").fixedSize() }
                        Text("Às \(Format.time(group.minutes))")
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(look.accent)
                }
                Text(title).rounded(17).lineLimit(2).minimumScaleFactor(0.8)
            }
            .padding(.leading, 4)
            Spacer(minLength: 4)
            if let group = moment.doses { capsules(group) }
        }
        .padding(.top, 13)
        .padding([.horizontal, .bottom], 11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var title: String {
        guard let group = moment.doses else { return "Sem vitaminas hoje" }
        let left = group.doses.count { !$0.isTaken }
        return left == 0 ? "Tudo tomado" : left == 1 ? "Tome esta" : "Tome estas \(left)"
    }

    /// Três cabem mais baixas. Com mais, as que sobram vão num botão só.
    private func capsules(_ group: Glance.DoseGroup) -> some View {
        let shown = group.doses.count > 3 ? Array(group.doses.sorted { !$0.isTaken && $1.isTaken }.prefix(2)) : group.doses
        let height: CGFloat = group.doses.count > 2 ? 28 : 42
        let others = group.doses.filter { dose in !shown.contains { $0.id == dose.id } }
        return VStack(spacing: 5) {
            ForEach(shown) { dose in
                if dose.isTaken {
                    Pill(name: dose.name, color: color(dose), isTaken: true, height: height)
                } else {
                    Button(intent: WidgetAction.take(doses: [dose.id], group: group.minutes, day: moment.day.key).intent) {
                        Pill(name: dose.name, color: color(dose), isTaken: false, height: height)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Tomei, \(dose.name)")
                }
            }
            if !others.isEmpty {
                let left = group.doses.filter { !$0.isTaken }
                Button(intent: WidgetAction.take(doses: left.map(\.id), group: group.minutes, day: moment.day.key).intent) {
                    Text(left.isEmpty ? "e mais \(others.count)" : "Tomei todas")
                        .rounded(14)
                        .frame(maxWidth: .infinity, minHeight: height)
                        .foregroundStyle(look.onButton)
                        .background(look.button, in: .capsule)
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// A mesma vitamina tem sempre a mesma cor.
    private func color(_ dose: Glance.Dose) -> Color {
        guard look.kind != .tinted else { return .white.opacity(0.75) }
        let colors = [
            Color(red: 0.85, green: 0.54, blue: 0.17), Color(red: 0.93, green: 0.71, blue: 0.25),
            Color(red: 0.31, green: 0.58, blue: 0.43), Color(red: 0.78, green: 0.36, blue: 0.27),
            Color(red: 0.56, green: 0.73, blue: 0.63),
        ]
        return colors[dose.name.unicodeScalars.reduce(0) { $0 + Int($1.value) } % colors.count]
    }
}

private struct Pill: View {
    @Environment(\.look) private var look
    let name: String
    let color: Color
    let isTaken: Bool
    let height: CGFloat

    var body: some View {
        HStack(spacing: 7) {
            ZStack {
                color.opacity(isTaken ? 0 : 1)
                if isTaken {
                    Image(systemName: "checkmark").font(.system(size: 14, weight: .bold)).foregroundStyle(look.accent)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: 34)
            Text(name)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .opacity(isTaken ? 0.7 : 1)
            Spacer(minLength: 4)
        }
        .frame(height: height)
        .background(look.capsule.opacity(isTaken ? 0.45 : 1))
        .clipShape(.capsule)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isTaken ? "Tomada" : "")
    }
}
