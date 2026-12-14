import DietDomain
import Foundation
import Synchronization

/// Grava o diário fora da thread principal: um toque nunca espera o disco.
///
/// Uma gravação por vez, sempre com a versão mais nova. Toques rápidos em sequência viram uma gravação só.
public final class DiaryWriter: Sendable {
    private struct State {
        var pending: Diary?
        var notes = ""
        var succeeded = true
    }

    private let file: DiaryFile
    private let activity: ActivityLog
    private let state = Mutex(State())
    private let queue = DispatchQueue(label: "dieta.gravacao", qos: .userInitiated)

    public init(file: DiaryFile) {
        self.file = file
        activity = ActivityLog(folder: file.folder)
    }

    /// Anota uma ação no histórico de atividade, na mesma fila da gravação.
    public func note(_ text: String) {
        state.withLock { $0.notes += text + "\n" }
        queue.async { self.writeNotes() }
    }

    private func writeNotes() {
        let notes = state.withLock { state in
            defer { state.notes = "" }
            return state.notes
        }
        if !notes.isEmpty { activity.append(notes) }
    }

    /// - Parameter onFailure: chamado na fila de gravação.
    public func save(_ diary: Diary, onFailure: @escaping @Sendable () -> Void) {
        state.withLock { $0.pending = diary }
        queue.async { if !self.writePending() { onFailure() } }
    }

    /// Espera o que falta gravar. Responde se a última gravação deu certo.
    public func finish() -> Bool {
        queue.sync {
            _ = writePending()
            writeNotes()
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
