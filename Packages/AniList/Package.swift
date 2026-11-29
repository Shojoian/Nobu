// swift-tools-version: 6.0
import PackageDescription

// AniList GraphQL client (MIT, see LICENSE), kept in this repository.
let package = Package(
    name: "AniList",
    platforms: [.macOS(.v12), .iOS(.v15)],
    products: [
        .library(name: "anilist", targets: ["anilist"])
    ],
    targets: [
        .target(name: "anilist")
    ],
    swiftLanguageModes: [.v6]
)
