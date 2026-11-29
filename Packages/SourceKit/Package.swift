// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SourceKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "SourceKit", targets: ["SourceKit"])
    ],
    targets: [
        .target(name: "SourceKit")
    ],
    swiftLanguageModes: [.v6]
)
