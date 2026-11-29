// swift-tools-version: 6.0
import PackageDescription

// MangaBaka API client (MIT, see LICENSE), kept in this repository. Sources/MangaBakaSDK/Generated was
// produced by swift-openapi-generator from MangaBaka's OpenAPI document.
let package = Package(
    name: "MangaBaka",
    platforms: [.macOS(.v12), .iOS(.v15)],
    products: [
        .library(name: "MangaBakaSDK", targets: ["MangaBakaSDK"])
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-openapi-runtime", .upToNextMinor(from: "1.13.2")),
        .package(url: "https://github.com/apple/swift-openapi-urlsession", .upToNextMinor(from: "1.3.2")),
        .package(url: "https://github.com/apple/swift-http-types", from: "1.5.1")
    ],
    targets: [
        .target(
            name: "MangaBakaSDK",
            dependencies: [
                .product(name: "HTTPTypes", package: "swift-http-types"),
                .product(name: "OpenAPIRuntime", package: "swift-openapi-runtime"),
                .product(name: "OpenAPIURLSession", package: "swift-openapi-urlsession")
            ]
        )
    ],
    swiftLanguageModes: [.v6]
)
