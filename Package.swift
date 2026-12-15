// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "NahtKey",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "NahtKeyCore", targets: ["NahtKeyCore"]),
        .executable(name: "NahtKey", targets: ["NahtKeyApp"])
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.11.0")
    ],
    targets: [
        .target(name: "NahtKeyCore"),
        .executableTarget(name: "NahtKeyApp", dependencies: ["NahtKeyCore", .product(name: "Sparkle", package: "Sparkle")]),
        .testTarget(name: "NahtKeyCoreTests", dependencies: ["NahtKeyCore"]),
        .testTarget(name: "NahtKeyAppTests", dependencies: ["NahtKeyApp"])
    ]
)
