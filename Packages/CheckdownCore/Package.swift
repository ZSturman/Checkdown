// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "CheckdownCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "CheckdownCore", targets: ["PokerKit", "DecisionKit", "SessionKit", "SlumbotKit", "TableVision", "PracticeTable", "MirrorKit", "CheckdownUI"]),
    ],
    targets: [
        .target(name: "PokerKit"),
        .target(name: "DecisionKit", dependencies: ["PokerKit"]),
        .target(name: "SessionKit", dependencies: ["PokerKit", "DecisionKit"]),
        .target(name: "SlumbotKit", dependencies: ["PokerKit", "SessionKit"]),
        .target(name: "TableVision", dependencies: ["PokerKit", "SessionKit"]),
        .target(name: "PracticeTable", dependencies: ["PokerKit", "DecisionKit", "SessionKit", "TableVision"], resources: [.process("Resources")]),
        .target(name: "MirrorKit", dependencies: ["SessionKit", "TableVision", "PracticeTable"]),
        .target(name: "CheckdownUI", dependencies: ["MirrorKit", "PokerKit", "DecisionKit", "SessionKit", "SlumbotKit", "TableVision", "PracticeTable"]),
        .testTarget(name: "PokerKitTests", dependencies: ["PokerKit"]),
        .testTarget(name: "DecisionKitTests", dependencies: ["DecisionKit"]),
        .testTarget(name: "SessionKitTests", dependencies: ["SessionKit"]),
        .testTarget(name: "SlumbotKitTests", dependencies: ["SlumbotKit"]),
        .testTarget(name: "TableVisionTests", dependencies: ["PracticeTable"], resources: [.copy("Fixtures")]),
    ]
)
