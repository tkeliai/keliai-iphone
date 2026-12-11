// swift-tools-version: 6.0
// Logika be UI: modeliai pagal OpenAPI, API klientas, Vilniaus datos, taisyklės, PKCE.
// Kompiliuojasi ir Linux'e (CI `swift test` be Mac), todėl tik Foundation.
import PackageDescription

let package = Package(
    name: "KeliaiKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "KeliaiKit", targets: ["KeliaiKit"])],
    targets: [
        .target(name: "KeliaiKit"),
        .testTarget(name: "KeliaiKitTests", dependencies: ["KeliaiKit"]),
    ]
)
