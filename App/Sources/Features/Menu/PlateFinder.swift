import CoreImage
import DietDomain
import UIKit
import Vision

/// Acha o prato dentro de uma imagem criada, para o círculo pegar ele inteiro e centrado.
///
/// O gerador quase nunca põe o prato bem no meio da célula, nem do mesmo tamanho: cortar a célula às cegas deixava a
/// borda do prato cortada de um lado e fundo sobrando do outro.
nonisolated enum PlateFinder {
    /// O recorte do prato dentro de `area`, em pixels da imagem. `nil` quando não deu para achar com segurança.
    static func crop(in image: UIImage, area: CGRect) async -> PhotoCrop? {
        guard let cgImage = image.cgImage else { return nil }
        let size = image.size
        return await Task.detached(priority: .userInitiated) {
            // A imagem reduzida mede em pontos o mesmo que em pixels; se não, converte.
            let scale = Double(cgImage.width) / size.width
            let pixels = CGRect(x: area.minX * scale, y: area.minY * scale, width: area.width * scale, height: area.height * scale)
                .integral.intersection(CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
            guard !pixels.isEmpty, let cell = cgImage.cropping(to: pixels) else { return nil }
            // A visão acha a comida, e o prato branco some no fundo claro: em volta dela vai uma faixa da borda do prato.
            // Sem a visão, o contraste com o fundo já pega o prato inteiro.
            let (found, margin): (CGRect, Double)
            if let food = foreground(in: cell) { (found, margin) = (food, 1.4) } else if let plate = contrast(in: cell) {
                (found, margin) = (plate, 1.04)
            } else { return nil }
            // Pequeno demais é outra coisa; a célula inteira não diz nada que o corte da grade já não diga.
            let longest = max(found.width, found.height), shortest = min(pixels.width, pixels.height)
            guard longest > shortest * 0.3, found.width * found.height < pixels.width * pixels.height * 0.97 else { return nil }
            let plate = CGRect(
                x: (pixels.minX + found.minX) / scale, y: (pixels.minY + found.minY) / scale,
                width: found.width / scale, height: found.height / scale)
            // A folga em volta nunca passa da célula, para não mostrar um pedaço do prato do lado.
            return PhotoCrop(fitting: plate, in: size, margin: min(margin, max(shortest / longest, 1)))
        }.value
    }

    /// O que a visão do iOS separa do fundo: na prática, a comida. Em pixels da célula, origem em cima.
    private static func foreground(in cell: CGImage) -> CGRect? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cell)
        guard (try? handler.perform([request])) != nil, let result = request.results?.first, !result.allInstances.isEmpty,
            let mask = try? result.generateScaledMaskForImage(forInstances: result.allInstances, from: handler)
        else { return nil }
        return bounds(of: mask)
    }

    /// Os pixels de máscara acesos, como retângulo.
    private static func bounds(of mask: CVPixelBuffer) -> CGRect? {
        CVPixelBufferLockBaseAddress(mask, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(mask) else { return nil }
        let (width, height, row) = (CVPixelBufferGetWidth(mask), CVPixelBufferGetHeight(mask), CVPixelBufferGetBytesPerRow(mask))
        // A máscara vem em float de 32 bits, de 0 a 1.
        guard CVPixelBufferGetPixelFormatType(mask) == kCVPixelFormatType_OneComponent32Float else { return nil }
        var (minX, minY, maxX, maxY) = (width, height, -1, -1)
        for y in stride(from: 0, to: height, by: 2) {
            let line = (base + y * row).assumingMemoryBound(to: Float.self)
            for x in stride(from: 0, to: width, by: 2) where line[x] > 0.5 {
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX > minX, maxY > minY else { return nil }
        return CGRect(x: minX, y: minY, width: maxX - minX + 2, height: maxY - minY + 2)
    }

    /// Sem a visão (no simulador, por exemplo): o que difere da cor das bordas, que nas imagens criadas é um fundo liso.
    private static func contrast(in cell: CGImage) -> CGRect? {
        let side = 160
        guard let context = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.draw(cell, in: CGRect(x: 0, y: 0, width: side, height: side))
        guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        func pixel(_ x: Int, _ y: Int) -> (Int, Int, Int) {
            let i = (y * side + x) * 4
            return (Int(data[i]), Int(data[i + 1]), Int(data[i + 2]))
        }
        // A cor do fundo: a mediana da moldura de fora, que não se deixa levar pela borda de um prato encostado nela.
        var red: [Int] = [], green: [Int] = [], blue: [Int] = []
        for i in 0..<side {
            for (x, y) in [(i, 0), (i, side - 1), (0, i), (side - 1, i)] {
                let p = pixel(x, y)
                red.append(p.0); green.append(p.1); blue.append(p.2)
            }
        }
        func median(_ values: [Int]) -> Int { values.sorted()[values.count / 2] }
        let ground = (median(red), median(green), median(blue))
        var (minX, minY, maxX, maxY) = (side, side, -1, -1)
        for y in 0..<side {
            for x in 0..<side {
                let p = pixel(x, y)
                guard abs(p.0 - ground.0) + abs(p.1 - ground.1) + abs(p.2 - ground.2) > 30 else { continue }
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            }
        }
        guard maxX > minX, maxY > minY else { return nil }
        // Na memória, a primeira linha é a de cima da imagem.
        let scaleX = Double(cell.width) / Double(side), scaleY = Double(cell.height) / Double(side)
        return CGRect(
            x: Double(minX) * scaleX, y: Double(minY) * scaleY,
            width: Double(maxX - minX + 1) * scaleX, height: Double(maxY - minY + 1) * scaleY)
    }
}
