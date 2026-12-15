// swift-tools-version: 6.0
import PackageDescription

// As dependências só apontam para baixo; o compilador impede o contrário.
//
//   App (SwiftUI) → DietApplication → DietStorage  → DietDomain
//                 ↘ DietExchange    ↗ (só DietDomain)
//                 ↘ ChatGPT           (não conhece nenhum)
//                 ↘ DietGlance      ↗ (só DietDomain), também usado por Widgets
let package = Package(
    name: "DietaCore",
    defaultLocalization: "pt-BR",
    platforms: [.iOS("26.0"), .macOS(.v15)],
    products: [
        .library(name: "DietaCore", targets: ["DietDomain", "DietExchange", "DietApplication", "DietGlance", "ChatGPT"]),
        // Só o que a extensão precisa: ela tem pouca memória.
        .library(name: "DietGlance", targets: ["DietGlance"]),
    ],
    targets: [
        .target(name: "DietDomain"),
        .target(name: "ChatGPT"),
        .target(name: "DietExchange", dependencies: ["DietDomain"], resources: [.process("Resources")]),
        .target(name: "DietGlance", dependencies: ["DietDomain"]),
        .target(name: "DietStorage", dependencies: ["DietDomain"]),
        .target(name: "DietApplication", dependencies: ["DietDomain", "DietStorage"]),
        .testTarget(name: "DietDomainTests", dependencies: ["DietDomain", "DietExchange"]),
        .testTarget(name: "ChatGPTTests", dependencies: ["ChatGPT"]),
        .testTarget(name: "DietGlanceTests", dependencies: ["DietGlance", "DietExchange"]),
        .testTarget(
            name: "DietExchangeTests", dependencies: ["DietExchange"], resources: [.process("no-pique-v2.json")]),
        .testTarget(
            name: "DietStorageTests", dependencies: ["DietStorage", "DietExchange"],
            resources: [
                .process("dieta-v1.json"), .process("dieta-v1-editada.json"), .process("dieta-v1-editada.txt"),
                .process("dieta-v2.json"), .process("dieta-v2.txt"),
            ]),
        .testTarget(name: "DietApplicationTests", dependencies: ["DietApplication", "DietExchange"]),
    ]
)
