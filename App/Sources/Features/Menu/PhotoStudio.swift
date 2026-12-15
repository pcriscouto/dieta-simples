import DietDomain
import DietExchange
import ImagePlayground
import SwiftUI

extension View {
    /// O iOS cria a imagem aqui dentro, pelo Image Playground: o login do ChatGPT em outros apps não gera imagens.
    /// O estilo pedido é o do ChatGPT, mas quem decide o modelo é o iOS, então a tela não promete um nome.
    /// - Parameter onCreate: a imagem criada; `nil` se não deu para ler o arquivo.
    func photoStudio(
        isPresented: Binding<Bool>, descriptions: [String], onCreate: @escaping (Data?) -> Void, onCancel: @escaping () -> Void
    ) -> some View {
        imagePlaygroundSheet(isPresented: isPresented, concepts: PhotoPrompt.concepts(descriptions).map { .text($0) }) { file in
            // O arquivo é temporário: lê antes de a folha fechar.
            onCreate(try? Data(contentsOf: file))
        } onCancellation: {
            onCancel()
        }
        .imagePlaygroundGenerationStyle(.externalProvider, in: [.externalProvider])
        .modifier(PhotoStudioOptions(grid: PhotoGrid.studio(dishes: descriptions.count)))
    }
}

/// Sem rostos da fototeca e no formato da grade.
private struct PhotoStudioOptions: ViewModifier {
    let grid: PhotoGrid

    func body(content: Content) -> some View {
        if #available(iOS 26.4, *) { content.imagePlaygroundOptions(options) } else { content }
    }

    @available(iOS 26.4, *) private var options: ImagePlaygroundOptions {
        var options = ImagePlaygroundOptions()
        options.personalization = .disabled
        // O Xcode 26 não conhece o tamanho.
        #if compiler(>=6.4)
            if #available(iOS 27.0, *) {
                options.sizeSpecification = .closest(to: CGSize(width: grid.columns * 512, height: grid.rows * 512))
            }
        #endif
        return options
    }
}
