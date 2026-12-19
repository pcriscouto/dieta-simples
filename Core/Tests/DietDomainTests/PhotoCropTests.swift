import CoreGraphics
import DietDomain
import Testing

struct PhotoCropTests {
    let size = CGSize(width: 1600, height: 900)

    @Test func startsWithTheLargestCenteredSquare() {
        #expect(PhotoCrop().rect(in: size) == CGRect(x: 350, y: 0, width: 900, height: 900))
    }

    @Test func followsTheFinger() {
        var crop = PhotoCrop()
        // 300 pontos na tela mostram 900 pixels: cada ponto vale três.
        crop.move(by: CGSize(width: 50, height: 40), frame: 300, in: size)
        let rect = crop.rect(in: size)
        #expect(abs(rect.minX - 200) < 0.001 && abs(rect.minY) < 0.001)
    }

    @Test func neverLeavesTheImage() {
        var crop = PhotoCrop()
        let bounds = CGRect(origin: .zero, size: size).insetBy(dx: -0.001, dy: -0.001)
        crop.setZoom(9, in: size)
        #expect(crop.zoom == PhotoCrop.maxZoom)
        for (x, y) in [(5000.0, 5000.0), (-9000, -9000)] {
            crop.move(by: CGSize(width: x, height: y), frame: 300, in: size)
            #expect(bounds.contains(crop.rect(in: size)))
            var wide = crop
            wide.setZoom(0.2, in: size)
            #expect(wide.zoom == 1 && bounds.contains(wide.rect(in: size)))
        }
    }

    @Test func fitsWhatWasFoundWithRoomAround() {
        // Um prato um pouco à esquerda e acima: o círculo vai até ele, inteiro.
        let plate = CGRect(x: 300, y: 100, width: 500, height: 480)
        let rect = PhotoCrop(fitting: plate, in: size, margin: 1.1).rect(in: size)
        #expect(abs(rect.width - 550) < 0.001 && abs(rect.midX - plate.midX) < 0.001 && abs(rect.midY - plate.midY) < 0.001)
        // Encostado na borda, o quadrado para nela em vez de sair da imagem.
        let edge = PhotoCrop(fitting: CGRect(x: 0, y: 0, width: 400, height: 400), in: size).rect(in: size)
        #expect(edge.minX >= -0.001 && edge.minY >= -0.001)
        // Maior que a imagem: o maior quadrado que cabe.
        #expect(PhotoCrop(fitting: CGRect(x: 0, y: 0, width: 1600, height: 900), in: size).zoom == 1)
    }

    @Test func gridGivesEachDishItsCell() {
        let size = CGSize(width: 1536, height: 1024)
        let grid = PhotoGrid(dishes: 5)
        for index in 0..<grid.cells {
            let rect = grid.crop(of: index, in: size).rect(in: size)
            let cell = CGRect(x: Double(index % 3) * 512, y: Double(index / 3) * 512, width: 512, height: 512)
            #expect(cell.contains(rect))
            #expect(abs(rect.midX - cell.midX) < 0.01 && abs(rect.midY - cell.midY) < 0.01)
            #expect(rect.width > 480)
        }
        #expect(PhotoGrid(dishes: 1).crop(of: 0, in: size) == PhotoCrop())
    }
}
