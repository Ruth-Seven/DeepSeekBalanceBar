// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "DeepSeekBalanceBar",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "DeepSeekBalanceBar", targets: ["DeepSeekBalanceBar"])
    ],
    targets: [
        .executableTarget(
            name: "DeepSeekBalanceBar",
            linkerSettings: [
                .linkedFramework("AppKit")
            ]
        )
    ]
)
