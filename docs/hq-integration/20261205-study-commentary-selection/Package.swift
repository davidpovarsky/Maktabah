// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "OriginalStudyPaneBindingTests", platforms: [.macOS(.v15)], targets: [.testTarget(name: "OriginalStudyPaneBindingTests", path: ".", exclude: ["Package.swift", "StudyPaneBindingTests.json"], sources: ["StudyPaneBindingTests.swift"])])
