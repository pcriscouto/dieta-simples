// swift-tools-version: 6.0
import PackageDescription

// As dependências só apontam para baixo; o compilador impede o contrário.
//
//   App (SwiftUI) → DietApplication → DietStorage  → DietDomain
//                 ↘ DietExchange    ↗ (só DietDomain)
let package = Package(
    name: "DietaCore",
    defaultLocalization: "pt-BR",
    platforms: [.iOS("26.0"), .macOS(.v15)],
    products: [.library(name: "DietaCore", targets: ["DietDomain", "DietExchange", "DietApplication"])],
    targets: [
        .target(name: "DietDomain"),
        .target(name: "DietExchange", dependencies: ["DietDomain"], resources: [.process("Resources")]),
        .target(name: "DietStorage", dependencies: ["DietDomain"]),
        .target(name: "DietApplication", dependencies: ["DietDomain", "DietStorage"]),
        .testTarget(name: "DietDomainTests", dependencies: ["DietDomain", "DietExchange"]),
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
