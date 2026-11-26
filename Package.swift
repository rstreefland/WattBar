// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WattBar",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "WattBarCore", targets: ["WattBarCore"]),
        .executable(name: "WattBar", targets: ["WattBar"])
    ],
    targets: [
        .target(
            name: "WattBarCore",
            linkerSettings: [
                .linkedFramework("IOKit"),
                .linkedFramework("Foundation")
            ]
        ),
        .executableTarget(
            name: "WattBar",
            dependencies: ["WattBarCore"],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Charts"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "WattBarCoreTests",
            dependencies: ["WattBarCore"]
        )
    ]
)
