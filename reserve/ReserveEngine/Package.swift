// swift-tools-version: 5.9
import PackageDescription

// Le moteur de calcul de Réserve : du Swift pur, sans interface ni stockage. Se teste seul, sur Mac comme sur Linux.
let package = Package(
    name: "ReserveEngine",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "ReserveEngine", targets: ["ReserveEngine"])],
    targets: [
        .target(name: "ReserveEngine", resources: [.process("Resources/baremes.json")]),
        .testTarget(name: "ReserveEngineTests", dependencies: ["ReserveEngine"]),
    ]
)
