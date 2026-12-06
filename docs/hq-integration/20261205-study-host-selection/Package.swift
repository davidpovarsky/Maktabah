// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "StudyHostSelectionBinding",
    platforms: [.macOS(.v14)],
    targets: [
        .testTarget(
            name: "StudyHostSelectionBindingTests",
            path: "Tests",
            exclude: ["StudyHostSelectionBindingTests.json"],
            sources: ["StudyHostSelectionBindingTests.swift"]
        )
    ]
)
