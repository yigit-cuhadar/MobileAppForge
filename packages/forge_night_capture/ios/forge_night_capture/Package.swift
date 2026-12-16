// swift-tools-version: 5.9

import PackageDescription

// NightCaptureCore holds the session's arithmetic and the night log's
// encoding, free of Flutter and the audio and motion frameworks. With
// FORGE_NIGHT_CAPTURE_CORE set the package is that target and its tests
// alone, so they run on a Mac without Flutter's generated framework:
//   FORGE_NIGHT_CAPTURE_CORE=1 swift test --package-path packages/forge_night_capture/ios/forge_night_capture
let coreOnly = Context.environment["FORGE_NIGHT_CAPTURE_CORE"] != nil

let core = Target.target(name: "NightCaptureCore")

let package = Package(
    name: "forge_night_capture",
    // The core alone builds and tests on the Mac running them. iOS 18 for
    // AVAudioFile.close(), which ends a segment's file (SegmentWriter).
    platforms: coreOnly ? [.macOS("13.0")] : [.iOS("18.0")],
    products: [
        .library(
            name: "forge-night-capture",
            targets: [coreOnly ? "NightCaptureCore" : "forge_night_capture"])
    ],
    dependencies: coreOnly
        ? []
        : [.package(name: "FlutterFramework", path: "../FlutterFramework")],
    targets: coreOnly
        ? [
            core,
            .testTarget(name: "NightCaptureCoreTests", dependencies: ["NightCaptureCore"]),
        ]
        : [
            core,
            .target(
                name: "forge_night_capture",
                dependencies: [
                    "NightCaptureCore",
                    .product(name: "FlutterFramework", package: "FlutterFramework"),
                ]
            ),
        ]
)
