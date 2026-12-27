// swift-tools-version: 6.0
import PackageDescription

#if os(Linux)
let dependencies: [Package.Dependency] = [
    .package(url: "https://github.com/apple/swift-crypto.git", exact: "3.12.3")
]
let modelDependencies: [Target.Dependency] = [.product(name: "Crypto", package: "swift-crypto")]
#else
let dependencies: [Package.Dependency] = []
let modelDependencies: [Target.Dependency] = []
#endif

let package = Package(
    name: "TorahPDFKit",
    platforms: [.iOS("27.0")],
    products: [
        .library(name: "TorahPDFKit", targets: ["TorahPDFKit"])
    ],
    dependencies: dependencies,
    targets: [
        .target(name: "PDFTextModel", dependencies: modelDependencies),
        .target(name: "TorahPDFKit", dependencies: ["PDFTextModel"]),
        .testTarget(
            name: "PDFTextModelTests",
            dependencies: ["PDFTextModel"],
            resources: [.process("Fixtures")]
        ),
        .testTarget(name: "TorahPDFKitTests", dependencies: ["TorahPDFKit", "PDFTextModel"])
    ],
    swiftLanguageModes: [.v6]
)
