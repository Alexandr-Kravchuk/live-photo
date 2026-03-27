// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "LivePhoto",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "live-photo", targets: ["LivePhotoCLI"]),
        .library(name: "LivePhotoKit", targets: ["LivePhotoKit"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser.git", from: "1.5.0")
    ],
    targets: [
        .executableTarget(
            name: "LivePhotoCLI",
            dependencies: ["LivePhotoKit"]
        ),
        .target(
            name: "LivePhotoKit",
            dependencies: [
                .product(name: "ArgumentParser", package: "swift-argument-parser")
            ]
        ),
        .testTarget(
            name: "LivePhotoKitTests",
            dependencies: ["LivePhotoKit"]
        )
    ]
)
