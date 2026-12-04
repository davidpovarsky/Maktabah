// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "HanlinHostCheck",
    platforms: [.iOS("27.0"), .macOS(.v26)],
    dependencies: [
        .package(name: "HanlinAgentSDK", path: "/Users/m1/builds/otz-final05-current-reader73ff-20261203/SDK73ff/Packages/HanlinAgentSDK"),
        .package(name: "HanlinPlatform", path: "/Users/m1/builds/otz-final05-current-reader73ff-20261203/SDK73ff/Packages/HanlinPlatform"),
        .package(name: "HanlinTorahTools", path: "/Users/m1/builds/otz-final05-current-reader73ff-20261203/SDK73ff/Packages/HanlinTorahTools"),
        .package(name: "OtzariaActionCore", path: "/Users/m1/builds/otz-final05-current-reader73ff-20261203/Maktabah/Source/Otzaria/Actions"),
        .package(url: "https://github.com/davidpovarsky/TorahInspectorKit.git", revision: "fc4b0aca347e6ad9f9172231b3f06d0fba184fea")
    ],
    targets: [
        .target(name: "OtzariaHanlinHostAdapter", dependencies: [
            .product(name: "HanlinHostContracts", package: "HanlinAgentSDK"),
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform"),
            .product(name: "HanlinTorahTools", package: "HanlinTorahTools"),
            .product(name: "TorahInspectorCore", package: "TorahInspectorKit"),
            .product(name: "OtzariaActionCore", package: "OtzariaActionCore")
        ], sources: ["OtzariaHanlinHostAdapter.swift", "OtzariaHanlinTorahInstallation.swift"]),
        .testTarget(name: "OtzariaHanlinHostAdapterTests", dependencies: [
            "OtzariaHanlinHostAdapter",
            .product(name: "HanlinAgentCore", package: "HanlinAgentSDK"),
            .product(name: "HanlinHostContracts", package: "HanlinAgentSDK"),
            .product(name: "HanlinPlatformContracts", package: "HanlinPlatform"),
            .product(name: "TorahInspectorCore", package: "TorahInspectorKit"),
            .product(name: "OtzariaActionCore", package: "OtzariaActionCore")
        ], sources: ["AdapterTests.swift"])
    ],
    swiftLanguageModes: [.v6]
)
