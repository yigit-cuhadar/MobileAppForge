// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "forge_device",
    platforms: [
        .iOS("13.0")
    ],
    products: [
        .library(name: "forge-device", targets: ["forge_device"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "forge_device",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ]
        )
    ]
)
