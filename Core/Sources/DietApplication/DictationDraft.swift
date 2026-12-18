import Foundation

/// Cada hipótese do reconhecedor substitui o mesmo trecho, sem acumular palavras.
public struct DictationDraft: Sendable {
    public let original: String
    private let before: String
    private let after: String

    public init(_ original: String, selection: Range<String.Index>? = nil) {
        self.original = original
        if let selection, selection.lowerBound >= original.startIndex, selection.upperBound <= original.endIndex,
           let lower = selection.lowerBound.samePosition(in: original), let upper = selection.upperBound.samePosition(in: original) {
            before = String(original[..<lower])
            after = String(original[upper...])
        } else {
            before = original
            after = ""
        }
    }

    public func inserting(_ speech: String) -> String {
        let words = speech.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty else { return original }
        return before + separator(before, words) + words + separator(words, after) + after
    }

    private func separator(_ left: String, _ right: String) -> String {
        guard let a = left.last, let b = right.first, !a.isWhitespace, !b.isWhitespace,
              !"([{“/".contains(a), !".,;:!?)]}”/".contains(b) else { return "" }
        return " "
    }
}
