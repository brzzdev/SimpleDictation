// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "SpeechBench",
  platforms: [.macOS("27.0")],
  dependencies: [.package(name: "transcribe-cpp", path: "../tcpp/bindings/swift")],
  targets: [
    .executableTarget(
      name: "SpeechBench",
      dependencies: [.product(name: "TranscribeCpp", package: "transcribe-cpp")],
      swiftSettings: [.swiftLanguageMode(.v5)],
      linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
    )
  ]
)
