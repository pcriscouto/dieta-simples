import Foundation
import DietApplication
import Testing

struct DictationDraftTests {
    @Test func insertsAtCursorWithoutAccumulatingPartialResults() {
        let text = "Comi pão."
        let cursor = text.index(before: text.endIndex)
        let draft = DictationDraft(text, selection: cursor..<cursor)
        #expect(draft.inserting("com") == "Comi pão com.")
        #expect(draft.inserting(" com queijo ") == "Comi pão com queijo.")
        #expect(draft.inserting("   ") == text)
        #expect(draft.original == text)
    }

    @Test func replacesOnlySelectionAndKeepsUnicodeAndSpacing() throws {
        let text = "☕ Café com chá, às oito."
        let range = try #require(text.range(of: "chá"))
        let draft = DictationDraft(text, selection: range)
        #expect(draft.inserting("leite") == "☕ Café com leite, às oito.")
        #expect(draft.inserting("") == text)
        #expect(DictationDraft("Eu comi ").inserting("dois ovos") == "Eu comi dois ovos")
        #expect(DictationDraft("").inserting("Pode confirmar") == "Pode confirmar")
        #expect(DictationDraft("Prato").inserting("de hoje") == "Prato de hoje")
    }
}
