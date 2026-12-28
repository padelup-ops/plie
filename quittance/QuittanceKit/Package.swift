// swift-tools-version: 5.9
import PackageDescription

// Le cœur de Quittance, sans écran.
// - QuittanceEngine : les règles (montants en lettres, prorata, quittance ou reçu, révision IRL). Swift pur : Mac et Linux.
// - QuittancePDF : la mise en page des documents, avec Core Text. Le même code sert sur l'iPhone et dans les tests sur Mac.
// - QuittanceData : ce qui est enregistré sur l'appareil, avec SwiftData.
let package = Package(
    name: "QuittanceKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "QuittanceKit", targets: ["QuittanceEngine", "QuittancePDF", "QuittanceData"]),
    ],
    targets: [
        .target(name: "QuittanceEngine", resources: [.process("Resources/irl.json")]),
        .target(name: "QuittancePDF", dependencies: ["QuittanceEngine"]),
        .target(name: "QuittanceData", dependencies: ["QuittanceEngine"]),
        .testTarget(name: "QuittanceEngineTests", dependencies: ["QuittanceEngine"]),
        .testTarget(name: "QuittancePDFTests", dependencies: ["QuittancePDF"]),
        .testTarget(name: "QuittanceDataTests", dependencies: ["QuittanceData"]),
    ]
)
