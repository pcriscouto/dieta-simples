import DietApplication
import DietDomain
import SwiftUI

/// Na primeira vez, oferece os lembretes; depois, é onde escolher como, quando e de quê.
struct RemindersSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model
    @Environment(ReminderCenter.self) private var reminders
    @Environment(\.scenePhase) private var scenePhase
    @State private var blocked = Blocked()

    /// O que o iPhone não deixa este app mostrar.
    private struct Blocked: Equatable {
        var notifications = false
        var live = false
    }

    private var settings: ReminderSettings { model.diary.reminderSettings }
    private var isOn: Bool { model.diary.wantsReminders == true }

    var body: some View {
        Group {
            if model.diary.wantsReminders == nil { FittedSheet { offer } } else { editor }
        }
        // A permissão pode ter mudado nos Ajustes do iPhone.
        .task(id: scenePhase) { if isOn { await checkBlocked() } }
    }

    // MARK: Primeira vez

    private var offer: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Quer um lembrete na hora certa?").display(.title2)
                Text("Cada refeição com as vitaminas dela. Você marca ali mesmo, sem abrir o app.").foregroundStyle(.muted)
            }
            ReminderStylePicker(style: style, background: .ground)
            VStack(spacing: 0) {
                Button("Ativar lembretes") { turn(on: true) }.buttonStyle(.pill(.filled))
                Button("Agora não") {
                    turn(on: false)
                    dismiss()
                }
                .buttonStyle(.pill(.plain, height: 46))
            }
            .font(.headline)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Ajustes

    private var editor: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                Toggle(isOn: Binding { isOn } set: { turn(on: $0) }) {
                    Text("Lembretes").display(.largeTitle).accessibilityAddTraits(.isHeader)
                }
                .tint(.leaf)
                if isOn {
                    if blocked.notifications || blocked.live && settings.style == .live { warning }
                    section("Como", note: styleNote) { ReminderStylePicker(style: style) }
                    section("Quando") { leads }
                    section("Refeições", note: mealsNote) { meals }
                    section("Vitaminas") { vitamins }
                } else {
                    Text("Ligue para ser avisado na hora de cada refeição e vitamina.").foregroundStyle(.muted)
                }
            }
            .padding(20)
            .padding(.top, 12)
        }
        .scrollIndicators(.hidden)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Color.ground)
        .foregroundStyle(.ink)
        .sensoryFeedback(.selection, trigger: settings)
    }

    private func section(_ title: String, note: String? = nil, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).display(.title3).accessibilityAddTraits(.isHeader)
            content()
            if let note { Text(note).font(.footnote).foregroundStyle(.muted).contentTransition(.opacity) }
        }
    }

    private var styleNote: String {
        switch settings.style {
        case .notification: "Aparece na hora e vai para a central de notificações."
        case .live:
            "Fica na tela bloqueada até você marcar. O iPhone deixa cinco prontos por vez; os seguintes chegam como aviso até "
            + "você abrir o app."
        }
    }

    private var mealsNote: String? {
        guard !settings.muted.isEmpty, settings.eveningCheck else { return nil }
        return "As vitaminas de uma refeição sem lembrete aparecem no resumo da noite."
    }

    private var leads: some View {
        HStack(spacing: 8) {
            ForEach(ReminderSettings.leads, id: \.self) { lead in
                let isChosen = settings.lead == lead
                Button(lead == 0 ? "Na hora" : "\(lead) min antes") { adjust { $0.lead = lead } }
                    .buttonStyle(LeadStyle(isChosen: isChosen))
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
    }

    private var meals: some View {
        let choices = model.diet?.reminderChoices ?? []
        return card(choices) { choice in
            Toggle(isOn: Binding { !settings.muted.contains(choice.id) } set: { isOn in
                adjust { if isOn { $0.muted.remove(choice.id) } else { $0.muted.insert(choice.id) } }
            }) {
                HStack(spacing: 14) {
                    Plate(dish: choice.meal.options[choice.meal.preferredIndex], symbol: choice.meal.symbol)
                        .frame(width: 44)
                        .saturation(settings.muted.contains(choice.id) ? 0 : 1)
                        .opacity(settings.muted.contains(choice.id) ? 0.5 : 1)
                    label(choice.meal.name, choice.times)
                }
            }
        }
    }

    private var vitamins: some View {
        VStack(spacing: 0) {
            if model.diet?.hasLooseVitamins == true {
                Toggle(isOn: Binding { settings.looseVitamins } set: { isOn in adjust { $0.looseVitamins = isOn } }) {
                    label("Fora das refeições", "No horário de cada uma")
                }
                .padding(.vertical, 10)
                Hairline()
            }
            Toggle(isOn: Binding { settings.eveningCheck } set: { isOn in adjust { $0.eveningCheck = isOn } }) {
                label("Resumo da noite", "As vitaminas que faltaram no dia")
            }
            .padding(.vertical, 10)
            if settings.eveningCheck {
                DatePicker(
                    "Horário", selection: eveningTime, in: Self.date(18 * 60)...Self.date(23 * 60 + 30),
                    displayedComponents: .hourAndMinute
                )
                .padding(.bottom, 10)
            }
        }
        .tint(.leaf)
        .padding(.horizontal, 16)
        .background(.white, in: .rect(cornerRadius: 24))
    }

    private func card<Item: Identifiable>(_ items: [Item], @ViewBuilder row: @escaping (Item) -> some View) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                if index > 0 { Hairline().padding(.leading, 58) }
                row(item).padding(.vertical, 10)
            }
        }
        .tint(.leaf)
        .padding(.horizontal, 16)
        .background(.white, in: .rect(cornerRadius: 24))
    }

    private func label(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title).display(.headline)
            Text(detail).font(.subheadline).foregroundStyle(.muted)
        }
    }

    private var warning: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(
                blocked.notifications
                    ? "O iPhone está bloqueando os avisos deste app."
                    : "As Atividades ao Vivo estão desligadas para este app. Enquanto isso, os lembretes chegam como avisos."
            )
            .font(.subheadline)
            OpenSettingsButton(isNotifications: blocked.notifications)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: .rect(cornerRadius: 24))
    }

    // MARK: Mudanças

    private var style: Binding<ReminderSettings.Style> {
        Binding { settings.style } set: { new in adjust { $0.style = new } }
    }

    private var eveningTime: Binding<Date> {
        Binding { Self.date(settings.eveningMinutes) } set: { date in
            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
            adjust { $0.eveningMinutes = (parts.hour ?? 21) * 60 + (parts.minute ?? 0) }
        }
    }

    private static func date(_ minutes: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: minutes / 60, minute: minutes % 60)) ?? .now
    }

    private func adjust(_ change: (inout ReminderSettings) -> Void) {
        withAnimation(.snappy) { model.edit("ajustou lembretes") { diary, _ in diary.adjustReminders(change) } }
    }

    private func checkBlocked() async {
        blocked = Blocked(notifications: await reminders.isBlocked(), live: LiveReminders.isBlocked)
    }

    private func turn(on isOn: Bool) {
        let isFirstTime = model.diary.wantsReminders == nil
        withAnimation(.snappy) { model.edit("lembretes") { diary, _ in diary.setReminders(isOn) } }
        guard isOn else { return }
        Task {
            let isAllowed = await reminders.authorize()
            // O iOS recusa os avisos entregues antes da permissão.
            model.refresh()
            await checkBlocked()
            // Bloqueado, a folha continua aberta para dizer como resolver.
            if isFirstTime, isAllowed { dismiss() }
        }
    }
}

private struct OpenSettingsButton: View {
    @Environment(\.openURL) private var openURL
    let isNotifications: Bool

    var body: some View {
        Button("Abrir Ajustes") {
            let address = isNotifications ? UIApplication.openNotificationSettingsURLString : UIApplication.openSettingsURLString
            if let url = URL(string: address) { openURL(url) }
        }
        .font(.subheadline.weight(.semibold))
        .buttonStyle(.pill(.soft, height: 44))
    }
}

private struct LeadStyle: ButtonStyle {
    let isChosen: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(isChosen ? .white : .ink)
            .background(isChosen ? Color.leaf : .white, in: .rect(cornerRadius: 18))
            .contentShape(.rect)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}
