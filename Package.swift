// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "RuGateway",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "GatewayCore"),
        .executableTarget(name: "RuGateway", dependencies: ["GatewayCore"]),
        .testTarget(name: "GatewayCoreTests", dependencies: ["GatewayCore"]),
    ],
    swiftLanguageModes: [.v5]
)
