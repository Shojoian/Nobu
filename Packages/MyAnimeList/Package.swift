// swift-tools-version: 6.0
import PackageDescription

// MyAnimeList API client (MIT, see LICENSE), kept in this repository.
let package = Package(
    name: "MyAnimeList",
    platforms: [.macOS(.v12), .iOS(.v15)],
    products: [
        .library(name: "mal", targets: ["mal"])
    ],
    targets: [
        .target(name: "mal")
    ],
    swiftLanguageModes: [.v6]
)
