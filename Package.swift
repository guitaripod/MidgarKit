// swift-tools-version: 6.0
import Foundation
import PackageDescription

let xtoolStrings: [PackageDescription.Resource] = ProcessInfo.processInfo.environment["LIBRA_XTOOL"] != nil
    ? [.copy("Resources/Localizable.xcstrings")]
    : [.process("Resources/Localizable.xcstrings")]


let package = Package(
    name: "MidgarKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v16), .macOS(.v13), .tvOS(.v16), .visionOS(.v1)],
    products: [
        .library(name: "MidgarKit", targets: ["MidgarKit"]),
        .library(name: "MidgarCore", targets: ["MidgarCore"]),
        .library(name: "MidgarOffers", targets: ["MidgarOffers"]),
        .library(name: "MidgarOffersUI", targets: ["MidgarOffersUI"]),
        .library(name: "MidgarCommerce", targets: ["MidgarCommerce"]),
        .library(name: "MidgarCommerceUI", targets: ["MidgarCommerceUI"]),
        .library(name: "MidgarCredits", targets: ["MidgarCredits"]),
        .library(name: "MidgarCreditsUI", targets: ["MidgarCreditsUI"]),
        .library(name: "MidgarAccount", targets: ["MidgarAccount"]),
        .library(name: "MidgarUI", targets: ["MidgarUI"]),
        .library(name: "MidgarPortal", targets: ["MidgarPortal"]),
        .library(name: "MidgarIntelligence", targets: ["MidgarIntelligence"]),
        .library(name: "MidgarDemo", targets: ["MidgarDemo"]),
        .library(name: "MidgarStage", targets: ["MidgarStage"]),
        .library(name: "MidgarBoard", targets: ["MidgarBoard"]),
        .library(name: "MidgarBoardUI", targets: ["MidgarBoardUI"]),
        .library(name: "MidgarMedia", targets: ["MidgarMedia"]),
        .library(name: "MidgarMediaUI", targets: ["MidgarMediaUI"])
    ],
    targets: [
        .target(
            name: "MidgarCore",
            resources: xtoolStrings
        ),
        .target(name: "MidgarOffers", dependencies: ["MidgarCore"], exclude: ["README.md"]),
        .target(
            name: "MidgarCommerce",
            dependencies: ["MidgarCore", "MidgarOffers"],
            exclude: ["README.md"],
            resources: xtoolStrings
        ),
        .target(
            name: "MidgarCredits",
            dependencies: ["MidgarCore", "MidgarCommerce"],
            exclude: ["README.md"],
            resources: xtoolStrings
        ),
        .target(
            name: "MidgarCommerceUI",
            dependencies: ["MidgarCommerce", "MidgarOffers", "MidgarOffersUI", "MidgarUI", "MidgarStage"],
            exclude: ["README.md"],
            resources: xtoolStrings
        ),
        .target(
            name: "MidgarOffersUI",
            dependencies: ["MidgarOffers", "MidgarUI", "MidgarStage"],
            exclude: ["README.md"],
            resources: xtoolStrings
        ),
        .target(
            name: "MidgarCreditsUI",
            dependencies: ["MidgarCommerceUI", "MidgarCredits", "MidgarStage", "MidgarUI"],
            exclude: ["README.md"],
            resources: xtoolStrings
        ),
        .target(name: "MidgarAccount", dependencies: ["MidgarCore"]),
        .target(
            name: "MidgarUI",
            dependencies: ["MidgarCore", "MidgarStage"],
            exclude: ["Sidebar/README.md", "Tabs/README.md"],
            resources: xtoolStrings
        ),
        .target(
            name: "MidgarPortal",
            dependencies: ["MidgarCore", "MidgarOffers", "MidgarOffersUI", "MidgarStage", "MidgarUI"],
            resources: xtoolStrings + [
                .process("Resources/catalog.fallback.json"),
                .copy("Resources/icons"),
                .copy("PrivacyInfo.xcprivacy")
            ]
        ),
        .target(
            name: "MidgarIntelligence",
            dependencies: ["MidgarCore"],
            exclude: ["README.md"],
            resources: xtoolStrings
        ),
        .target(name: "MidgarDemo", dependencies: ["MidgarCore"], exclude: ["README.md"]),
        .target(name: "MidgarStage", dependencies: ["MidgarCore"], exclude: ["README.md"]),
        .target(
            name: "MidgarBoard",
            dependencies: ["MidgarCore", "MidgarIntelligence"],
            exclude: ["README.md"],
            resources: [.copy("PrivacyInfo.xcprivacy")]
        ),
        .target(
            name: "MidgarBoardUI",
            dependencies: ["MidgarBoard", "MidgarCore", "MidgarUI"],
            exclude: ["README.md"],
            resources: xtoolStrings + [.copy("Resources/QuickAction")]
        ),
        .target(
            name: "MidgarMedia",
            exclude: ["README.md"]
        ),
        .target(
            name: "MidgarMediaUI",
            dependencies: ["MidgarCore", "MidgarMedia", "MidgarUI"],
            exclude: ["README.md"],
            resources: xtoolStrings
        ),
        .target(
            name: "MidgarKit",
            dependencies: [
                "MidgarCore",
                "MidgarOffers",
                "MidgarOffersUI",
                "MidgarCommerce",
                "MidgarCommerceUI",
                "MidgarCredits",
                "MidgarCreditsUI",
                "MidgarAccount",
                "MidgarUI",
                "MidgarPortal",
                "MidgarIntelligence",
                "MidgarDemo",
                "MidgarStage",
                "MidgarBoard",
                "MidgarBoardUI",
                "MidgarMedia",
                "MidgarMediaUI"
            ]
        ),
        .testTarget(name: "MidgarCoreTests", dependencies: ["MidgarCore"]),
        .testTarget(name: "MidgarOffersTests", dependencies: ["MidgarOffers", "MidgarCore"]),
        .testTarget(name: "MidgarOffersUITests", dependencies: ["MidgarOffersUI", "MidgarOffers", "MidgarCore", "MidgarUI", "MidgarStage"]),
        .testTarget(
            name: "MidgarCommerceTests",
            dependencies: ["MidgarCommerce", "MidgarOffers", "MidgarCore"],
            exclude: ["StoreKitIntegrationTests.swift", "Products.storekit"]
        ),
        .testTarget(
            name: "MidgarCommerceUITests",
            dependencies: ["MidgarCommerceUI", "MidgarCommerce", "MidgarOffers", "MidgarUI"],
            exclude: ["PaywallSnapshotTests.swift", "PlanPaywallSnapshotTests.swift", "Paywall.storekit"]
        ),
        .testTarget(
            name: "MidgarCreditsTests",
            dependencies: ["MidgarCredits", "MidgarCommerce", "MidgarCore"]
        ),
        .testTarget(
            name: "MidgarCreditsUITests",
            dependencies: ["MidgarCreditsUI", "MidgarCredits", "MidgarCommerce", "MidgarUI"]
        ),
        .testTarget(name: "MidgarAccountTests", dependencies: ["MidgarAccount"]),
        .testTarget(name: "MidgarUITests", dependencies: ["MidgarUI"]),
        .testTarget(name: "MidgarPortalTests", dependencies: ["MidgarPortal", "MidgarCore"]),
        .testTarget(name: "MidgarIntelligenceTests", dependencies: ["MidgarIntelligence"]),
        .testTarget(name: "MidgarDemoTests", dependencies: ["MidgarDemo"]),
        .testTarget(name: "MidgarStageTests", dependencies: ["MidgarStage"]),
        .testTarget(name: "MidgarBoardTests", dependencies: ["MidgarBoard", "MidgarCore"]),
        .testTarget(name: "MidgarBoardUITests", dependencies: ["MidgarBoardUI", "MidgarBoard", "MidgarCore", "MidgarUI"]),
        .testTarget(name: "MidgarMediaTests", dependencies: ["MidgarMedia"]),
        .testTarget(name: "MidgarMediaUITests", dependencies: ["MidgarMediaUI", "MidgarMedia"]),
        .testTarget(name: "MidgarKitTests", dependencies: ["MidgarKit"])
    ],
    swiftLanguageModes: [.v6]
)
