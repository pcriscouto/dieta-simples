import SwiftUI

extension URL {
    static let site = URL(string: "https://readaa.app/pt/dieta-simples")!
    static let privacy = URL(string: "https://readaa.app/pt/dieta-simples/privacy")!
    static let sourceCode = URL(string: "https://github.com/pcriscouto/dieta-simples")!
    static let openAIPrivacy = URL(string: "https://openai.com/policies/privacy-policy/")!
    static let foodData = URL(string: "https://fdc.nal.usda.gov")!
    static let productData = URL(string: "https://br.openfoodfacts.org")!
}

/// De onde vêm os números, como os dados são tratados e onde pedir ajuda.
struct AboutSheet: View {
    var body: some View {
        FittedSheet {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 14) {
                    Image(.logo).resizable().scaledToFit().frame(width: 54, height: 54).accessibilityHidden(true)
                    Text("Dieta Simples").display(.title).accessibilityAddTraits(.isHeader)
                }
                group {
                    row("Privacidade", "hand.raised", .privacy)
                    Hairline()
                    row("Ajuda", "questionmark.circle", .site)
                    Hairline()
                    row("Código do app", "chevron.left.forwardslash.chevron.right", .sourceCode)
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Fontes das calorias").display(.title3).accessibilityAddTraits(.isHeader)
                    group {
                        row("USDA FoodData Central", "carrot", .foodData)
                        Hairline()
                        row("Open Food Facts", "barcode", .productData)
                    }
                    Text("As calorias são estimativas. O app não substitui médico nem nutricionista: fale com um antes de mudar a dieta.")
                        .font(.footnote).foregroundStyle(.muted).padding(.horizontal, 4)
                }
            }
        }
    }

    private func group(@ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 0, content: content).background(Color.ground, in: .rect(cornerRadius: 22))
    }

    private func row(_ title: String, _ symbol: String, _ url: URL) -> some View {
        Link(destination: url) {
            HStack(spacing: 14) {
                Image(systemName: symbol).foregroundStyle(.leaf).frame(width: 26)
                Text(title).fontWeight(.semibold)
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.right").font(.footnote.weight(.semibold)).foregroundStyle(.muted)
            }
            .padding(.horizontal, 18)
            .frame(minHeight: 54)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
