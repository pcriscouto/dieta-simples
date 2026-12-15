import UIKit

/// Um trabalho que demora, como um pedido ao ChatGPT: continua por um tempo se a pessoa sair do app e, se for o caso, não
/// deixa a tela apagar.
enum LongWork {
    /// Quantos trabalhos pedem a tela acesa: o fim de um não apaga a do outro.
    private static var awake = 0 {
        didSet { UIApplication.shared.isIdleTimerDisabled = awake > 0 }
    }

    static func run(keepsScreenOn: Bool = false, _ work: () async -> Void) async {
        let time = BackgroundTime()
        if keepsScreenOn { awake += 1 }
        defer {
            if keepsScreenOn { awake -= 1 }
            time.end()
        }
        await work()
    }

    /// O iOS encerra o app que não devolve este tempo quando ele acaba.
    private final class BackgroundTime {
        private var id = UIBackgroundTaskIdentifier.invalid

        init() { id = UIApplication.shared.beginBackgroundTask { [weak self] in self?.end() } }

        func end() {
            guard id != .invalid else { return }
            UIApplication.shared.endBackgroundTask(id)
            id = .invalid
        }
    }
}
