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
    targets: [
        // Metal-enabled whisper.cpp v1.9.1, prebuilt from source (see scripts/build-whisper-xcframework.sh).
        .binaryTarget(name: "CWhisper", path: "Frameworks/whisper.xcframework"),
        .executableTarget(
            name: "EasyWisper",
            dependencies: ["CWhisper"],
            path: "Sources/EasyWisper",
            linkerSettings: [
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("Foundation"),
                .linkedFramework("Accelerate"),
                .linkedLibrary("c++")
            ]
        )
    ]
)
