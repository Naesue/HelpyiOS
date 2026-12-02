// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "HelpyCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "HelpyCore", targets: ["HelpyCore"])],
    targets: [
        .target(name: "HelpyCore"),
        .testTarget(name: "HelpyCoreTests", dependencies: ["HelpyCore"]),
    ]
)
