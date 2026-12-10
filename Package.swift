// swift-tools-version:5.9
// Test-only package: `make build` and package.sh still compile Sources/ with swiftc directly.
// The library target is everything in Sources/ except main.swift (top-level app code).
// Run the tests with `make test` (swift test with the swift-testing plugin path).
import PackageDescription

let package = Package(
    name: "HUDLauncher",
    platforms: [.macOS(.v14)],
    targets: [
        .target(
            name: "HUDLauncherCore",
            path: "Sources",
            exclude: ["main.swift"]
        ),
        .testTarget(
            name: "HUDLauncherTests",
            dependencies: ["HUDLauncherCore"],
            path: "Tests/HUDLauncherTests"
        ),
    ]
)
