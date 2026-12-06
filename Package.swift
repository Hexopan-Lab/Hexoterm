// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "Hexoterm",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Hexoterm", targets: ["Hexoterm"]),
    ],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", revision: "37cc25eeb8f3a06a86b2f13179d3c570d61cf478"),
    ],
    targets: [
        // Pure model code: split layout, agent status tracking, persistence, fuzzy matching.
        .target(name: "HexotermKit"),
        .executableTarget(
            name: "Hexoterm",
            dependencies: ["HexotermKit", .product(name: "SwiftTerm", package: "SwiftTerm")],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "HexotermKitTests", dependencies: ["HexotermKit"]),
    ],
    swiftLanguageModes: [.v6]
)
