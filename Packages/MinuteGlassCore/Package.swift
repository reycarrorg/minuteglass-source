// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MinuteGlassCore",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MinuteGlassCore", targets: ["MinuteGlassCore"])
    ],
    targets: [
        .target(name: "MinuteGlassCore"),
        .testTarget(name: "MinuteGlassCoreTests", dependencies: ["MinuteGlassCore"])
    ]
)
