// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NestClean",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "NestClean", targets: ["NestCleanApp"]),
        .library(name: "DeviceModels", targets: ["DeviceModels"]),
        .library(name: "IPCClient", targets: ["IPCClient"]),
        .library(name: "MacUI", targets: ["MacUI"]),
    ],
    targets: [
        .target(
            name: "DesignTokens",
            path: "Sources/DesignTokens"
        ),
        .target(
            name: "DeviceModels",
            path: "Sources/DeviceModels"
        ),
        .target(
            name: "IPCClient",
            dependencies: ["DeviceModels"],
            path: "Sources/IPCClient"
        ),
        .target(
            name: "NativeBridges",
            dependencies: ["DeviceModels"],
            path: "Sources/NativeBridges"
        ),
        .target(
            name: "MediaEngine",
            dependencies: ["DeviceModels"],
            path: "Sources/MediaEngine"
        ),
        .target(
            name: "CloudClient",
            dependencies: ["DeviceModels"],
            path: "Sources/CloudClient"
        ),
        .target(
            name: "MacUI",
            dependencies: [
                "DesignTokens",
                "DeviceModels",
                "IPCClient",
                "NativeBridges",
                "MediaEngine",
                "CloudClient",
            ],
            path: "Sources/MacUI"
        ),
        .executableTarget(
            name: "NestCleanApp",
            dependencies: [
                "MacUI",
                "DesignTokens",
                "IPCClient",
                "DeviceModels",
            ],
            path: "Sources/NestCleanApp"
        ),
        .testTarget(
            name: "IPCClientTests",
            dependencies: ["IPCClient", "DeviceModels"],
            path: "Tests/IPCClientTests"
        ),
        .testTarget(
            name: "MediaEngineTests",
            dependencies: ["MediaEngine", "DeviceModels"],
            path: "Tests/MediaEngineTests"
        ),
        .testTarget(
            name: "NativeBridgesTests",
            dependencies: ["NativeBridges", "DeviceModels"],
            path: "Tests/NativeBridgesTests"
        ),
        .testTarget(
            name: "MacUITests",
            dependencies: ["MacUI", "DeviceModels"],
            path: "Tests/MacUITests"
        ),
        .testTarget(
            name: "CloudClientTests",
            dependencies: ["CloudClient"],
            path: "Tests/CloudClientTests"
        ),
    ]
)
