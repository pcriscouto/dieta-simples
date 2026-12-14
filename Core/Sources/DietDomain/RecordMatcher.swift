/// Liga o que foi marcado ao que o cardápio de agora prevê.
///
/// O cardápio de um dia pode mudar depois da marca: troca de tipo de dia, refeição nova, horário ou dieta nova. A marca
/// vale para a refeição, ou a dose, do mesmo horário, mesmo que ela tenha outro nome.
enum RecordMatcher {
    struct Record {
        let key: String
        /// O horário previsto quando foi marcada; as marcas antigas não têm.
        let minutes: Int?
    }

    struct Slot {
        let id: String
        let minutes: Int
    }

    /// Para cada vaga, a chave da marca que pertence a ela. Nenhuma marca serve a duas vagas.
    ///
    /// - Parameter window: distância máxima, em minutos, para a mesma marca valer num horário diferente.
    static func match(_ records: [Record], to slots: [Slot], window: Int) -> [Int: String] {
        var found: [Int: String] = [:]
        var left = records.sorted { $0.key < $1.key }

        func assign(_ accepts: (Record, Slot) -> Bool) {
            for (index, slot) in slots.enumerated() where found[index] == nil {
                guard let match = left.firstIndex(where: { accepts($0, slot) }) else { continue }
                found[index] = left.remove(at: match).key
            }
        }

        // 1. A mesma refeição, em um horário próximo.
        assign { record, slot in record.key == slot.id && abs((record.minutes ?? slot.minutes) - slot.minutes) <= window }
        // 2. A de horário mais próximo, começando pelos pares mais próximos de todos.
        let pairs = left.flatMap { record in
            slots.indices.compactMap { index in
                (record.minutes ?? usualMinutes(of: record.key)).map {
                    (key: record.key, index: index, distance: abs($0 - slots[index].minutes))
                }
            }
        }
        for pair in pairs.filter({ $0.distance <= window }).sorted(by: { ($0.distance, $0.index) < ($1.distance, $1.index) })
        where found[pair.index] == nil {
            guard let record = left.firstIndex(where: { $0.key == pair.key }) else { continue }
            found[pair.index] = left.remove(at: record).key
        }
        // 3. A mesma refeição, que mudou muito de horário.
        assign { $0.key == $1.id }
        return found
    }

    /// Sem o horário, o de costume do tipo da refeição, que faz parte da chave: "lunch-2", "omega-3/lunch".
    private static func usualMinutes(of key: String) -> Int? {
        let meal = key.split(separator: "/").last.flatMap { $0.split(separator: "-").first } ?? ""
        return MealType(rawValue: String(meal)).flatMap { $0 == .custom ? nil : $0.usualMinutes }
    }
}
