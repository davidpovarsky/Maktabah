// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MaayanotBackgroundCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "MaayanotBackgroundCore", targets: ["MaayanotBackgroundCore"])],
    dependencies: [.package(path: "../../../Otzaria/Actions")],
    targets: [
        .target(name: "MaayanotBackgroundCore",
                dependencies: [.product(name: "OtzariaActionCore", package: "Actions")], path: "Core"),
        .testTarget(name: "MaayanotBackgroundCoreTests",
                    dependencies: ["MaayanotBackgroundCore", .product(name: "OtzariaActionCore", package: "Actions")],
                    path: "Tests")
    ],
    swiftLanguageModes: [.v6]
)
