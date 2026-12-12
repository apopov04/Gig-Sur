// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "GigSur",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "GigSurApp", targets: ["GigSurApp"]),
        .executable(name: "gigsur", targets: ["gigsur"]),
    ],
    targets: [
        .target(name: "GigSurCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        .executableTarget(name: "GigSurApp", dependencies: ["GigSurCore"]),
        .executableTarget(name: "gigsur", dependencies: ["GigSurCore"]),
        .testTarget(name: "GigSurCoreTests", dependencies: ["GigSurCore"]),
    ],
    swiftLanguageModes: [.v5]
)
