// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "VitaBoard",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "VitaBoard", targets: ["VitaBoard"])
    ],
    targets: [
        .target(
            name: "VitaBoardCore",
            path: "Sources/VitaBoardCore",
            resources: [
                .copy("Rendering/Shaders.metal")
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("Carbon"),
                .linkedFramework("CoreText"),
                .linkedFramework("CoreGraphics")
            ]
        ),
        .executableTarget(
            name: "VitaBoard",
            dependencies: ["VitaBoardCore"],
            path: "Sources/VitaBoardApp"
        ),
        .testTarget(
            name: "VitaBoardTests",
            dependencies: ["VitaBoardCore"],
            path: "Tests/VitaBoardTests"
        )
    ]
)
