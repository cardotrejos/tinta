// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "TintaKit", platforms: [.macOS("15.0"), .iOS("17.4")],
    products: [
        .library(name: "TintaKit", targets: ["TintaKit"]),
        .library(name: "TintaZectrix", targets: ["TintaZectrix"]),
        .executable(name: "tinta", targets: ["tinta"])
    ],
    targets: [
        .binaryTarget(name: "TintaPixels", path: "Native/TintaPixels.xcframework"),
        .binaryTarget(name: "TintaLAN", path: "Native/TintaLAN.xcframework"),
        .binaryTarget(name: "TintaPaper", path: "Native/TintaPaper.xcframework"),
        .target(name: "TintaKit", dependencies: ["TintaPixels", "TintaPaper"], linkerSettings: [.linkedLibrary("z")]),
        .target(name: "TintaZectrix", dependencies: ["TintaKit", "TintaLAN"],
                linkerSettings: [.linkedFramework("SystemConfiguration")]),
        .executableTarget(name: "tinta", dependencies: ["TintaKit", "TintaZectrix"]),
        .testTarget(name: "TintaKitTests", dependencies: ["TintaKit", "TintaZectrix"])
    ]
)
