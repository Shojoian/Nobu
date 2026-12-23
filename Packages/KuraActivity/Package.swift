// swift-tools-version: 6.0

import PackageDescription

// What the app and its widget extension both need to know about the downloads Live Activity.
let package = Package(
    name: "KuraActivity",
    platforms: [.iOS(.v17)],
    products: [
        .library(name: "KuraActivity", targets: ["KuraActivity"])
    ],
    targets: [
        .target(name: "KuraActivity")
    ]
)
