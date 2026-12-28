// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "Wallflow",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "Wallflow", targets: ["Wallflow"])],
    targets: [
        .executableTarget(name: "Wallflow", path: "Sources/Wallflow"),
        .testTarget(name: "WallflowTests", dependencies: ["Wallflow"])
    ]
)
