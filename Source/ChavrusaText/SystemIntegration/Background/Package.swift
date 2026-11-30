// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MaktabahBackgroundCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "MaktabahBackgroundCore", targets: ["MaktabahBackgroundCore"])],
    dependencies: [.package(path: "../../../Otzaria/Actions")],
    targets: [
        .target(name: "MaktabahBackgroundCore",
                dependencies: [.product(name: "OtzariaActionCore", package: "Actions")], path: "Core"),
        .testTarget(name: "MaktabahBackgroundCoreTests",
                    dependencies: ["MaktabahBackgroundCore", .product(name: "OtzariaActionCore", package: "Actions")],
                    path: "Tests")
    ],
    swiftLanguageModes: [.v6]
)
