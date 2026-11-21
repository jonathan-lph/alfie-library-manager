// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MediaCatalogueKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "MediaCatalogueKit", targets: ["MediaCatalogueKit"]),
    ],
    targets: [
        .target(name: "MediaCatalogueKit"),
        .testTarget(name: "MediaCatalogueKitTests", dependencies: ["MediaCatalogueKit"]),
    ]
)
