// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TorahPDFKit",
    platforms: [.iOS("27.0")],
    products: [
        .library(name: "TorahPDFKit", targets: ["TorahPDFKit"])
    ],
    targets: [
        .target(name: "PDFTextModel"),
        .target(name: "TorahPDFKit", dependencies: ["PDFTextModel"])
    ],
    swiftLanguageModes: [.v6]
)
