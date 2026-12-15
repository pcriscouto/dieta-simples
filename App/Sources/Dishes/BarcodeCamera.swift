import SwiftUI
import Vision
import VisionKit

/// A câmera, à procura de um código de barras de produto.
struct BarcodeCamera: UIViewControllerRepresentable {
    let onRead: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let camera = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8])], qualityLevel: .balanced, isHighlightingEnabled: true)
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ camera: DataScannerViewController, context: Context) {
        context.coordinator.onRead = onRead
        if !camera.isScanning { try? camera.startScanning() }
    }

    static func dismantleUIViewController(_ camera: DataScannerViewController, coordinator: Coordinator) {
        camera.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onRead: onRead) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onRead: (String) -> Void

        init(onRead: @escaping (String) -> Void) { self.onRead = onRead }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let barcode) in addedItems {
                if let text = barcode.payloadStringValue { return onRead(text) }
            }
        }
    }
}
