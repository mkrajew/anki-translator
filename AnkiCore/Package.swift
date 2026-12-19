// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "AnkiCore",
    platforms: [
        .iOS("27.0"),
        .macOS("27.0"),
    ],
    products: [
        .library(name: "AnkiCore", targets: ["AnkiCore"]),
    ],
    targets: [
        .target(name: "AnkiCore"),
        .testTarget(
            name: "AnkiCoreTests",
            dependencies: ["AnkiCore"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
