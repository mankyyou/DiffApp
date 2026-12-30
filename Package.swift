// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DiffNote",
    platforms: [.macOS(.v13)],
    targets: [
        .target(name: "DiffCore"),
        .executableTarget(name: "DiffNote", dependencies: ["DiffCore"]),
        .executableTarget(name: "DiffCoreTests", dependencies: ["DiffCore"], path: "Tests/DiffCoreTests")
    ]
)
