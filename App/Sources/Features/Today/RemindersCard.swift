import DietApplication
import SwiftUI

/// Na primeira vez, oferece os lembretes; depois, é só a chave para ligar e desligar.
struct RemindersCard: View {
    @Environment(AppModel.self) private var model
    @Environment(ReminderCenter.self) private var reminders
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var isBlocked = false

    var body: some View {
        Group {
            if model.diary.wantsReminders == nil { offer } else { toggle }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(.white, in: .rect(cornerRadius: 24))
        .task(id: scenePhase) {
            // A permissão pode ter mudado nos Ajustes do iPhone.
            if model.diary.wantsReminders == true { isBlocked = await reminders.isBlocked() }
        }
    }

    private var offer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Quer um aviso na hora certa?").display(.headline)
            Text("Cada refeição com as vitaminas dela. Você marca no próprio aviso, sem abrir o app.")
                .font(.subheadline)
                .foregroundStyle(.muted)
            HStack(spacing: 8) {
                Button("Ativar lembretes") { turn(on: true) }.buttonStyle(.pill(.filled, height: 46))
                Button("Agora não") { turn(on: false) }.buttonStyle(.pill(.plain, height: 46, fullWidth: false))
            }
            .font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var toggle: some View {
        VStack(alignment: .leading, spacing: 10) {
            Toggle(isOn: Binding { model.diary.wantsReminders == true } set: { turn(on: $0) }) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Lembretes").display(.headline)
                    Text("Refeições e vitaminas, na hora").font(.subheadline).foregroundStyle(.muted)
                }
            }
            .tint(.leaf)
            if isBlocked, model.diary.wantsReminders == true {
                Text("O iPhone está bloqueando os avisos deste app.").font(.subheadline)
                Button("Abrir Ajustes") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.pill(.soft, height: 44))
            }
        }
    }

    private func turn(on isOn: Bool) {
        withAnimation(.snappy) { model.edit("lembretes") { diary, _ in diary.setReminders(isOn) } }
        guard isOn else { return }
        Task {
            isBlocked = await !reminders.authorize()
            // O iOS recusa os avisos entregues antes da permissão.
            model.refresh()
        }
    }
}
