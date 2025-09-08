// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "Glaiceon",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        // An xtool project should contain exactly one library product,
        // representing the main app.
        .library(
            name: "Glaiceon",
            targets: ["Glaiceon"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/stripe/stripe-ios", from: "23.0.0"),
    ],
    targets: [
        .target(
            name: "Glaiceon",
            dependencies: [
                .product(name: "StripePaymentSheet", package: "stripe-ios"),
                .product(name: "StripePayments", package: "stripe-ios"),
            ],
            resources: [
                .process("Configuration.plist")
            ]
        ),
    ]
)
