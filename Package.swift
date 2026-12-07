// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AgentTab",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "AgentIslandUI", targets: ["AgentIslandUI"]),
        .executable(name: "AgentTab", targets: ["CodexStatusIsland"])
    ],
    targets: [
        .target(name: "AgentIslandUI"),
        .executableTarget(name: "CodexStatusIsland", dependencies: ["AgentIslandUI"])
    ]
)
