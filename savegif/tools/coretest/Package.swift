// swift-tools-version:5.9
// Essais du cœur de SaveGIF hors d'un iPhone : `swift run` dans ce dossier (Linux ou Mac).
import PackageDescription

let package = Package(
    name: "coretest",
    targets: [
        .executableTarget(name: "coretest", path: "Sources/coretest")
    ]
)
