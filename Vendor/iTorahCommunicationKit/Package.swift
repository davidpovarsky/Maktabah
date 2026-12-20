// swift-tools-version:6.2
import PackageDescription
import Foundation
let boardPath = ProcessInfo.processInfo.environment["ITORAH_BOARD_PACKAGE"]
let scenePath = ProcessInfo.processInfo.environment["ITORAH_3D_KIT_PATH"]
let package = Package(
    name: "iTorahCommunicationKit",
    platforms: scenePath != nil ? [.iOS(.v18), .macOS(.v15), .macCatalyst(.v18)] :
        boardPath == nil ? [.iOS(.v16), .macOS(.v13), .macCatalyst(.v16)] :
        [.iOS(.v18), .macOS(.v14), .macCatalyst(.v18)],
    products: [.library(name: "iTorahCommunicationKit", targets: ["iTorahCommunicationKit"])],
    dependencies: ([boardPath, scenePath].compactMap { $0 }.map { Package.Dependency.package(path: $0) }) + [
        .package(url: "https://github.com/livekit/client-sdk-swift.git", exact: "2.21.0"),
        .package(url: "https://github.com/livekit/components-swift.git", exact: "0.1.7")
    ],
    targets: [
        .target(name: "iTorahCommunicationKit", dependencies: (boardPath == nil ? [] : [
            Target.Dependency.product(name: "iTorahBoardKit", package: "iTorahBoardKit"),
            .product(name: "iTorahBoardApple", package: "iTorahBoardKit")
        ]) + (scenePath == nil ? [] : [
            Target.Dependency.product(name: "iTorah3DKit", package: "iTorah3DKit"),
            .product(name: "iTorah3DApple", package: "iTorah3DKit")
        ]) + [
            .product(name: "LiveKit", package: "client-sdk-swift"),
            .product(name: "LiveKitComponents", package: "components-swift")
        ]),
        .testTarget(name: "iTorahCommunicationKitTests", dependencies: ["iTorahCommunicationKit"] +
                    (scenePath == nil ? [] : [.product(name: "iTorah3DApple", package: "iTorah3DKit")]),
                    resources: [.copy("Fixtures/vectors.json")])
    ],
    swiftLanguageModes: [.v5]
)
