// swift-tools-version: 5.9
import PackageDescription

// Le cœur de FoldView Clock : la géométrie de la « fenêtre » et le suivi de la tête.
// Rien ici ne dépend de l'interface ni du moteur 3D : `swift test` suffit pour tout vérifier, sur un Mac, sans simulateur.
let package = Package(
    name: "FoldViewCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [
        .library(name: "Projection", targets: ["Projection"]),
        .library(name: "HeadTracking", targets: ["HeadTracking"]),
    ],
    targets: [
        .target(name: "Projection"),
        .target(name: "HeadTracking", dependencies: ["Projection"]),
        .testTarget(name: "ProjectionTests", dependencies: ["Projection"]),
        .testTarget(name: "HeadTrackingTests", dependencies: ["HeadTracking", "Projection"]),
    ]
)
