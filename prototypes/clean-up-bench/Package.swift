// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "CleanUpBench",
  platforms: [.macOS("27.0")],
  targets: [.executableTarget(name: "CleanUpBench")]
)
