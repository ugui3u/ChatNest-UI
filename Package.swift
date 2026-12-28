// swift-tools-version: 5.9
import PackageDescription
let package = Package(
    name: "NestLogic", platforms: [.iOS(.v17), .macOS(.v13)],
    targets: [
        .target(name: "NestLogic", path: "Core"),
        .testTarget(name: "LogicTests", dependencies: ["NestLogic"], path: "Tests"),
    ])
