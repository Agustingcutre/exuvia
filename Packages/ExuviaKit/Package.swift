// swift-tools-version:5.10
import PackageDescription

// ExuviaKit holds everything except the thin app/extension targets:
// - ExuviaCore:     domain, engines, content, persistence (Foundation only, fully unit-tested)
// - ExuviaDesign:   design system, brand, generative Evolution renderer (SwiftUI)
// - ExuviaFeatures: screens, app model, platform services (SwiftUI; iOS-first, macOS-compilable for snapshots)
// - ExuviaSnapshots: developer tool that renders screens to PNG for visual audits without a simulator
let package = Package(
    name: "ExuviaKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v17), .macOS(.v14), .macCatalyst(.v17)],
    products: [
        .library(name: "ExuviaCore", targets: ["ExuviaCore"]),
        .library(name: "ExuviaDesign", targets: ["ExuviaDesign"]),
        .library(name: "ExuviaFeatures", targets: ["ExuviaFeatures"]),
    ],
    targets: [
        .target(
            name: "ExuviaCore",
            resources: [.process("Resources")]
        ),
        .target(
            name: "ExuviaDesign",
            dependencies: ["ExuviaCore"]
        ),
        .target(
            name: "ExuviaFeatures",
            dependencies: ["ExuviaCore", "ExuviaDesign"],
            resources: [.process("Resources")]
        ),
        .executableTarget(
            name: "ExuviaSnapshots",
            dependencies: ["ExuviaCore", "ExuviaDesign", "ExuviaFeatures"]
        ),
        .testTarget(
            name: "ExuviaCoreTests",
            dependencies: ["ExuviaCore"]
        ),
    ]
)
