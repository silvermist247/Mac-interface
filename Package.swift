// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "SnowComet",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "SnowComet", targets: ["SnowComet"])
    ],
    targets: [
        .executableTarget(name: "SnowComet")
    ]
)
