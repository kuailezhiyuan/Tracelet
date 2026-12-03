// swift-tools-version:5.9
import Foundation
import PackageDescription

let corePath = "sdk/rust-core/out/TraceletCore.xcframework"
let coreInfoPlist = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .appendingPathComponent(corePath)
    .appendingPathComponent("Info.plist")
let coreTarget: Target = FileManager.default.fileExists(atPath: coreInfoPlist.path)
    ? .binaryTarget(name: "TraceletCore", path: corePath)
    : .binaryTarget(
        name: "TraceletCore",
        url: "https://github.com/kuailezhiyuan/Tracelet/releases/download/tracelet-5d59b58ff49dac524fe5b1f470892aaf96d169bd/TraceletCore.xcframework.zip",
        checksum: "c9e3ce535d9df516c14c270b1d5ae66c9682e2789bd3de23377c741ea4a122ac"
    )

let package = Package(
    name: "TraceletSDK",
    platforms: [
        .iOS(.v14)
    ],
    products: [
        .library(
            name: "TraceletSDK",
            targets: ["TraceletSDK"]
        ),
    ],
    targets: [
        .target(
            name: "TraceletSDK",
            dependencies: ["TraceletCore"],
            path: "sdk/ios/Sources/TraceletSDK",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        ),
        coreTarget,
        .testTarget(
            name: "TraceletSDKTests",
            dependencies: ["TraceletSDK"],
            path: "sdk/ios/Tests/TraceletSDKTests"
        ),
    ]
)
