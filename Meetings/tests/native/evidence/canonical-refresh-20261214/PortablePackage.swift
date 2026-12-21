// swift-tools-version: 6.2
import PackageDescription
let package = Package(
    name: "StudyCanonicalRegression",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "iTorahCommunicationKit"),
        .testTarget(name: "iTorahCommunicationKitTests", dependencies: ["iTorahCommunicationKit"],
            resources: [.copy("Fixtures/vectors.json")])
    ],
    swiftLanguageModes: [.v5]
)
