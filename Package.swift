// swift-tools-version: 5.10
import PackageDescription

var products: [Product] = [.library(name: "CaptureCore", targets: ["CaptureCore"])]
var targets: [Target] = [
    .target(name: "CaptureCore"),
    .testTarget(name: "CaptureCoreTests", dependencies: ["CaptureCore"])
]
#if os(macOS)
products.append(.executable(name: "ClearCapture", targets: ["ClearCapture"]))
targets.append(.executableTarget(name: "ClearCapture", dependencies: ["CaptureCore"]))
targets.append(.testTarget(name: "ClearCaptureMacTests", dependencies: ["ClearCapture", "CaptureCore"]))
#endif

let package = Package(name: "ClearCapture", platforms: [.macOS(.v14)], products: products, targets: targets)
