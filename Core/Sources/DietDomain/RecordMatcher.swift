/// Liga o que foi marcado ao que o cardápio de agora prevê.
///
/// O cardápio de um dia pode mudar depois da marca: troca de tipo de dia, refeição nova, horário ou dieta nova. A marca
/// vale para a refeição, ou a dose, do mesmo horário, mesmo que ela tenha outro nome.
enum RecordMatcher {
    /// Para cada vaga, a posição da marca que pertence a ela. Nenhuma marca serve a duas vagas.
    ///
    /// - Parameter window: distância máxima, em minutos, para a mesma marca valer num horário diferente.
    static func match<Place: Slot>(
        _ records: [Planned<Place>], to slots: [(slot: Place, minutes: Int)], window: Int
    ) -> [Int: Int] {
        var found: [Int: Int] = [:]
        var left = Array(records.indices)

        func assign(_ accepts: (Planned<Place>, (slot: Place, minutes: Int)) -> Bool) {
            for (index, slot) in slots.enumerated() where found[index] == nil {
                guard let match = left.firstIndex(where: { accepts(records[$0], slot) }) else { continue }
                found[index] = left.remove(at: match)
            }
        }

        // 1. A mesma refeição, em um horário próximo.
        assign { $0.slot == $1.slot && abs(($0.minutes ?? $1.minutes) - $1.minutes) <= window }
        // 2. A de horário mais próximo, começando pelos pares mais próximos de todos.
        let pairs = left.flatMap { record in
            slots.indices.compactMap { index in
                (records[record].minutes ?? records[record].slot.usualMinutes).map {
                    (record: record, index: index, distance: abs($0 - slots[index].minutes))
                }
            }
        }
        for pair in pairs.filter({ $0.distance <= window })
            .sorted(by: { ($0.distance, $0.index, $0.record) < ($1.distance, $1.index, $1.record) })
        where found[pair.index] == nil {
            guard let record = left.firstIndex(of: pair.record) else { continue }
            found[pair.index] = left.remove(at: record)
        }
        // 3. A mesma refeição, que mudou muito de horário.
        assign { $0.slot == $1.slot }
        return found
    }
}
