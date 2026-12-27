// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "portal-render",
    platforms: [.macOS(.v14)],
    dependencies: [.package(name: "MidgarKit", path: "../..")],
    targets: [
        .executableTarget(
            name: "portal-render",
            dependencies: [
                .product(name: "MidgarMedia", package: "MidgarKit"),
                .product(name: "MidgarMediaUI", package: "MidgarKit"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6)])
    ]
)
