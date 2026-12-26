// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "see-screen",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "see-screen"),
        .testTarget(name: "see-screenTests", dependencies: ["see-screen"]),
    ],
    swiftLanguageModes: [.v5]
)
