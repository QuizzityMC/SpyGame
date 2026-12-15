// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AlpinePlow",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "AlpinePlow", targets: ["AlpinePlow"])
    ],
    targets: [
        .executableTarget(name: "AlpinePlow"),
        .testTarget(name: "AlpinePlowTests", dependencies: ["AlpinePlow"])
    ]
)
