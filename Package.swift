// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "TTSMenuBar",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "TTSMenuBar", targets: ["TTSMenuBar"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-testing.git", from: "0.15.0")
    ],
    targets: [
        .executableTarget(
            name: "TTSMenuBar",
            exclude: [
                "App/README.md",
                "Audio/README.md",
                "Models/README.md",
                "Providers/README.md",
                "Services/README.md",
                "UI/README.md",
                "Utilities/README.md"
            ],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Carbon"),
                .linkedFramework("Security"),
                .linkedFramework("SwiftUI")
            ]
        ),
        .testTarget(
            name: "TTSMenuBarTests",
            dependencies: [
                "TTSMenuBar",
                .product(name: "Testing", package: "swift-testing")
            ]
        )
    ]
)
