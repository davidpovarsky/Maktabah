// swift-tools-version:6.2
import PackageDescription
let package = Package(
    name: "iTorahCommunicationKit",
    platforms: [.iOS(.v16), .macOS(.v13), .macCatalyst(.v16)],
    products: [.library(name: "iTorahCommunicationKit", targets: ["iTorahCommunicationKit"])],
    dependencies: [
        .package(url: "https://github.com/livekit/client-sdk-swift.git", exact: "2.21.0"),
        .package(url: "https://github.com/livekit/components-swift.git", exact: "0.1.7")
    ],
    targets: [
        .target(name: "iTorahCommunicationKit", dependencies: [
            .product(name: "LiveKit", package: "client-sdk-swift"),
            .product(name: "LiveKitComponents", package: "components-swift")
        ]),
        .testTarget(name: "iTorahCommunicationKitTests", dependencies: ["iTorahCommunicationKit"],
                    resources: [.copy("Fixtures/vectors.json")])
    ],
    swiftLanguageModes: [.v5]
)
