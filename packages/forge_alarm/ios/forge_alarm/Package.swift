// swift-tools-version: 5.9

import PackageDescription

// AlarmCore holds the alarm's record, how ringing, snoozing and stopping
// move it, the tone's volume ramp, when the notification sounds instead of
// the tone and the audio session the ring borrows, free of Flutter and the
// audio and notification frameworks. With FORGE_ALARM_CORE set the package is
// that target and its tests alone, so they run on a Mac:
//   FORGE_ALARM_CORE=1 swift test --package-path packages/forge_alarm/ios/forge_alarm
let coreOnly = Context.environment["FORGE_ALARM_CORE"] != nil

let core = Target.target(name: "AlarmCore")

let package = Package(
    name: "forge_alarm",
    // The core alone builds and tests on the Mac running them.
    platforms: coreOnly ? [.macOS("13.0")] : [.iOS("15.0")],
    products: [
        .library(
            name: "forge-alarm",
            targets: [coreOnly ? "AlarmCore" : "forge_alarm"])
    ],
    dependencies: coreOnly
        ? []
        : [.package(name: "FlutterFramework", path: "../FlutterFramework")],
    targets: coreOnly
        ? [
            core,
            .testTarget(name: "AlarmCoreTests", dependencies: ["AlarmCore"]),
        ]
        : [
            core,
            .target(
                name: "forge_alarm",
                dependencies: [
                    "AlarmCore",
                    .product(name: "FlutterFramework", package: "FlutterFramework"),
                ]
            ),
        ]
)
