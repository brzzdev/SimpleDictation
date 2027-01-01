// swift-tools-version: 6.0
import PackageDescription

let package = Package(
	name: "PillLab",
	platforms: [.macOS("27.0")],
	dependencies: [
		.package(
			url: "https://github.com/Beingpax/Transcribe-cpp-swift",
			revision: "b1cc5c80eb7409f29648baa72b9e785d06055810")
	],
	targets: [
		.executableTarget(
			name: "PillLab",
			dependencies: [.product(name: "TranscribeCpp", package: "Transcribe-cpp-swift")],
			swiftSettings: [.swiftLanguageMode(.v5)],
			linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])])
	])
