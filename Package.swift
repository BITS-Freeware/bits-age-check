// swift-tools-version: 6.0
// BITS Age Check: one shared Declared Age Range check for iPhone, iPad, and Mac apps.
import PackageDescription

let package = Package(
    name: "bits-age-check",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "AgeCheck", targets: ["AgeCheck"]),
    ],
    targets: [
        // Pure decision logic. No Apple frameworks, so it builds and tests on Linux too.
        .target(name: "AgeCheckCore"),
        // The Apple glue: DeclaredAgeRange, PermissionKit, and StoreKit, all behind availability checks.
        .target(name: "AgeCheck", dependencies: ["AgeCheckCore"]),
        .testTarget(name: "AgeCheckCoreTests", dependencies: ["AgeCheckCore"]),
    ]
)
