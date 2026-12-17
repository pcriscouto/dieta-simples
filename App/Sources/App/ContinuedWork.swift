import BackgroundTasks

/// Um trabalho que a pessoa começou com um toque e que o iOS deixa terminar fora do app, mostrando o andamento na tela
/// bloqueada e na Dynamic Island. O simulador não tem isto.
final class ContinuedWork {
    private static let prefix = "com.liferoutine.dietasimples.dieta."
    private static let units: Int64 = 1000
    private var task: BGContinuedProcessingTask?
    private var state: (share: Double, detail: String)
    private var isOver: Bool?
    private let title: String
    private let onStop: () -> Void

    /// - Parameter onStop: a pessoa parou por lá, ou o iOS precisou do lugar.
    /// - Returns: `nil` se o iOS não aceitou; o trabalho segue só com o app aberto.
    init?(title: String, detail: String, onStop: @escaping () -> Void) {
        (self.title, self.onStop, state) = (title, onStop, (0, detail))
        // Registrar duas vezes o mesmo nome derruba o app.
        let id = Self.prefix + UUID().uuidString
        let isRegistered = BGTaskScheduler.shared.register(forTaskWithIdentifier: id, using: .main) { [weak self] task in
            nonisolated(unsafe) let task = task
            MainActor.assumeIsolated {
                guard let self, let task = task as? BGContinuedProcessingTask else { return task.setTaskCompleted(success: false) }
                self.began(task)
            }
        }
        guard isRegistered, (try? BGTaskScheduler.shared.submit(BGContinuedProcessingTaskRequest(identifier: id, title: title, subtitle: detail))) != nil
        else { return nil }
    }

    private func began(_ task: BGContinuedProcessingTask) {
        if let isOver { return task.setTaskCompleted(success: isOver) }
        self.task = task
        task.progress.totalUnitCount = Self.units
        task.expirationHandler = { [weak self] in
            Task { @MainActor in
                guard let self, self.isOver == nil else { return }
                self.finish(false)
                self.onStop()
            }
        }
        show()
    }

    /// - Parameter share: de 0 a 1. Nunca volta: para o iOS, um trabalho parado é um trabalho travado.
    func update(_ share: Double, _ detail: String) {
        state = (max(share, state.share), detail)
        show()
    }

    private func show() {
        guard let task else { return }
        task.progress.completedUnitCount = Int64(state.share * Double(Self.units))
        if task.subtitle != state.detail { task.updateTitle(title, subtitle: state.detail) }
    }

    func finish(_ success: Bool) {
        guard isOver == nil else { return }
        isOver = success
        if success { update(1, state.detail) }
        task?.setTaskCompleted(success: success)
        task = nil
    }
}
