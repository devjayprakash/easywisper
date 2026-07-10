// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "EasyWisper",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "EasyWisper", targets: ["EasyWisper"])
    ],
    dependencies: [
        .package(url: "https://github.com/exPHAT/SwiftWhisper.git", branch: "master")
    ],
    targets: [
        .executableTarget(
            name: "EasyWisper",
            dependencies: [
                .product(name: "SwiftWhisper", package: "SwiftWhisper")
            ],
            path: "Sources/EasyWisper"
        )
    ]
)
