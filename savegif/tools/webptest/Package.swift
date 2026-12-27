// swift-tools-version:5.9
// Essai de l'écriture WebP de SaveGIF hors d'un iPhone : `swift run webptest <fichier.webp>`.
import PackageDescription

let package = Package(
    name: "webptest",
    dependencies: [
        .package(url: "https://github.com/SDWebImage/libwebp-Xcode.git", exact: "1.5.0")
    ],
    targets: [
        .executableTarget(name: "webptest", dependencies: [.product(name: "libwebp", package: "libwebp-Xcode")],
                          path: "Sources/webptest")
    ]
)
