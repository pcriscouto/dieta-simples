import ChatGPT
import DietDomain
import DietExchange
import PDFKit
import UIKit

/// Um pedido pronto para o ChatGPT e como ele aparece na tela de leitura.
struct DietSource {
    let title: String
    let symbol: String
    let instructions: String
    let input: [ChatGPTInput]
    var heading = "Lendo sua\ndieta"
    /// O que aparece antes da primeira refeição chegar.
    var opening = "Abrindo a dieta"
    /// A dieta que está sendo mudada: com ela, dá para dizer quanto falta.
    var before: Diet?

    static let maxPhotos = 8
    /// Um PDF de dieta tem poucos MB. Acima disso o envio demoraria demais.
    private static let maxPDF = 20 * 1024 * 1024
    /// O bastante para ler letra miúda numa folha inteira.
    private static let photoPixels = 2048

    static func pdf(at url: URL) throws(Unreadable) -> DietSource {
        guard let data = url.contents, let document = PDFDocument(data: data), document.pageCount > 0 else {
            throw Unreadable(message: "Este arquivo não abre como PDF.")
        }
        guard !document.isLocked else { throw Unreadable(message: "Este PDF tem senha. Salve uma cópia sem senha e tente de novo.") }
        guard data.count <= maxPDF else { throw Unreadable(message: "Este PDF passa de 20 MB. Tente fotos das páginas.") }
        return DietSource(
            title: "\(url.lastPathComponent), \(document.pageCount.counted("página", "páginas"))", symbol: "doc.text",
            instructions: AIRequest.reading, input: [.pdf(data), .text("Esta é a minha dieta.")])
    }

    static func photos(_ contents: [Data]) async throws(Unreadable) -> DietSource {
        var photos: [ChatGPTInput] = []
        for content in contents.prefix(maxPhotos) {
            // Refazer a imagem também tira o local e a data em que ela foi tirada.
            if let data = await UIImage.reduced(from: content, maxPixels: photoPixels)?.jpegData(compressionQuality: 0.8) {
                photos.append(.jpeg(data))
            }
        }
        guard !photos.isEmpty, photos.count == min(contents.count, maxPhotos) else {
            throw Unreadable(message: "Não consegui abrir todas as fotos. Escolha de novo.")
        }
        return DietSource(
            title: photos.count.counted("foto", "fotos"), symbol: "photo", instructions: AIRequest.reading,
            input: photos + [.text("Esta é a minha dieta.")])
    }

    static func text(_ text: String) -> DietSource {
        DietSource(title: "Texto colado", symbol: "text.alignleft", instructions: AIRequest.reading, input: [.text(text)])
    }

    static func correction(_ text: String, of diet: Diet) -> DietSource {
        DietSource(
            title: text, symbol: "pencil", instructions: AIRequest.correcting(diet), input: [.text(text)],
            heading: "Mudando sua\ndieta", opening: "Mudando a dieta", before: diet)
    }

    /// Do zero, com as perguntas do app e as respostas da pessoa.
    static func creation(_ answers: String) -> DietSource {
        DietSource(
            title: "Suas respostas", symbol: "checklist", instructions: AIRequest.creating, input: [.text(answers)],
            heading: "Montando sua\ndieta", opening: "Fazendo as contas")
    }

    struct Unreadable: Error { let message: String }
}
