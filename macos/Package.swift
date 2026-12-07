// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PomeloMac",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v15),
    ],
    products: [
        .library(
            name: "PomeloCoreKit",
            targets: ["PomeloCoreKit"]
        ),
        .executable(
            name: "Pomelo",
            targets: ["Pomelo"]
        ),
    ],
    targets: [
        .target(
            name: "PomeloCoreKit",
            path: "Sources/PomeloCoreKit"
        ),
        .executableTarget(
            name: "Pomelo",
            dependencies: ["PomeloCoreKit"],
            path: "Sources/Pomelo"
        ),
        .testTarget(
            name: "PomeloCoreKitTests",
            dependencies: ["PomeloCoreKit"],
            path: "Tests/PomeloCoreKitTests"
        ),
    ]
)
