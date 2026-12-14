import DietDomain
import Foundation
import Synchronization

/// Grava o diário fora da thread principal: um toque nunca espera o disco.
///
/// Uma gravação por vez, sempre com a versão mais nova. Toques rápidos em sequência viram uma gravação só.
public final class DiaryWriter: Sendable {
    private struct State {
        var pending: Diary?
        var succeeded = true
    }

    private let file: DiaryFile
    private let state = Mutex(State())
    private let queue = DispatchQueue(label: "dieta.gravacao", qos: .userInitiated)

    public init(file: DiaryFile) { self.file = file }

    /// - Parameter onFailure: chamado na fila de gravação.
    public func save(_ diary: Diary, onFailure: @escaping @Sendable () -> Void) {
        state.withLock { $0.pending = diary }
        queue.async { if !self.writePending() { onFailure() } }
    }

    /// Espera o que falta gravar. Responde se a última gravação deu certo.
    public func finish() -> Bool {
        queue.sync {
            _ = writePending()
            return state.withLock { $0.succeeded }
        }
    }

    /// `true` também quando não havia nada a gravar.
    private func writePending() -> Bool {
        let diary = state.withLock { state in
            defer { state.pending = nil }
            return state.pending
        }
        guard let diary else { return true }
        let succeeded = (try? file.save(diary)) != nil
        state.withLock { $0.succeeded = succeeded }
        return succeeded
    }
}
