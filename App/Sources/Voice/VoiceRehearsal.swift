#if DEBUG
    /// O que um teste "fala", uma linha por escuta, separadas por `---`.
    enum VoiceRehearsal {
        private static var lines = Launch.speech?.components(separatedBy: "\n---\n")

        /// A próxima fala. Vazia quando acabaram. `nil` fora dos testes.
        static func next() -> String? { lines.map { _ in lines?.isEmpty == false ? lines!.removeFirst() : "" } }
    }
#endif
