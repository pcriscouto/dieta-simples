import AVFoundation
import DietApplication
import DietDomain
import SwiftUI
import VisionKit

/// Lê o código de barras, pela câmera ou escrito, e mostra o alimento para conferir.
struct BarcodeFoodView: View {
    private enum Camera { case asking, ready, denied, missing }

    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var camera = Camera.asking
    @State private var typed = ""
    @State private var reading: Barcode?
    @State private var form: FoodForm?
    let onAdd: (FoodPortion, Barcode?) -> Void

    var body: some View {
        Group {
            if let form { NewFoodView(form: form, onAdd: onAdd) } else { scanner }
        }
        .sensoryFeedback(.success, trigger: reading) { _, new in new != nil }
        .task(id: reading) {
            guard let reading else { return }
            let answer = await model.foodForm(for: reading)
            if !Task.isCancelled { form = answer }
        }
    }

    private var scanner: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                window
                    .frame(maxWidth: .infinity)
                    .frame(height: 210)
                    .background(.soft)
                    .clipShape(.rect(cornerRadius: 22))
                VStack(alignment: .leading, spacing: 12) {
                    LabeledField(title: "Ou escreva os números do código", prompt: "7891000100103", text: $typed)
                        .keyboardType(.numberPad)
                    if typed.count >= 13, Barcode(typed) == nil {
                        Text("Confira os números: este código não existe.").font(.footnote).foregroundStyle(.red)
                    }
                    Button("Buscar produto") { reading = Barcode(typed) }
                        .display(.title3)
                        .buttonStyle(.pill(.filled))
                        .disabled(Barcode(typed) == nil || reading != nil)
                        .opacity(Barcode(typed) == nil || reading != nil ? 0.4 : 1)
                }
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(.white)
        .foregroundStyle(.ink)
        .navigationTitle("Código de barras")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard DataScannerViewController.isSupported else { return camera = .missing }
            let isAllowed = await AVCaptureDevice.requestAccess(for: .video)
            camera = !isAllowed ? .denied : DataScannerViewController.isAvailable ? .ready : .missing
        }
    }

    @ViewBuilder private var window: some View {
        if reading != nil {
            ProgressView("Procurando o produto…")
        } else {
            switch camera {
            case .asking: ProgressView().accessibilityLabel("Abrindo a câmera")
            case .ready:
                BarcodeCamera { text in if reading == nil { reading = Barcode(text) } }
                    .accessibilityLabel("Câmera. Aponte para o código de barras")
                    .overlay(alignment: .bottom) {
                        Text("Aponte para o código de barras")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(.white, in: .capsule)
                            .padding(12)
                            .accessibilityHidden(true)
                    }
            case .denied:
                VStack(spacing: 12) {
                    Text("O app não tem permissão para usar a câmera.").multilineTextAlignment(.center)
                    Button("Abrir Ajustes") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.pill(.white, height: 44, fullWidth: false))
                }
                .padding(20)
            case .missing:
                Text("A câmera não está disponível agora.").multilineTextAlignment(.center).foregroundStyle(.muted).padding(20)
            }
        }
    }
}
