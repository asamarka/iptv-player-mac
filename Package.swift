// swift-tools-version:5.9
import PackageDescription

var products: [Product] = [.library(name: "IPTVCore", targets: ["IPTVCore"])]
var targets: [Target] = [
    // Playlist / guide parsing. Pure Foundation, so it also builds and tests on Linux.
    .target(name: "IPTVCore"),
    .testTarget(name: "IPTVCoreTests", dependencies: ["IPTVCore"]),
]

#if os(macOS)
products.append(.executable(name: "IPTVPlayer", targets: ["IPTVPlayer"]))
targets.append(.executableTarget(name: "IPTVPlayer", dependencies: ["IPTVCore"]))
#endif

let package = Package(
    name: "IPTVPlayer",
    platforms: [.macOS(.v14)],
    products: products,
    targets: targets
)
