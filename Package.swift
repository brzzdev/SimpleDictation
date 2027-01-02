// swift-tools-version:6.4

import PackageDescription

let package = Package(
	name: "SimpleDictation",
	platforms: [.macOS(.v27)],
	products: [
		.library(name: "App", targets: ["App"]),
	],
	dependencies: [
		// TCA 2 has no tags, so the branch plus the committed Package.resolved is the pin.
		.package(url: "https://github.com/pointfreeco/TCA26", branch: "main"),
	],
	targets: [
		.target(
			name: "App",
			dependencies: [
				"AppFeature",
				.product(name: "ComposableArchitecture", package: "TCA26"),
			],
		),
		.target(
			name: "AppFeature",
			dependencies: [
				.product(name: "ComposableArchitecture", package: "TCA26"),
			],
		),
		.testTarget(
			name: "AppFeatureTests",
			dependencies: [
				"AppFeature",
				.product(name: "ComposableArchitecture", package: "TCA26"),
			],
		),
	],
)

for target in package.targets {
	target.swiftSettings = target.swiftSettings ?? []
	target.swiftSettings?.append(contentsOf: [
		.enableUpcomingFeature("ExistentialAny"),
		.enableUpcomingFeature("ImmutableWeakCaptures"),
		.enableUpcomingFeature("InferIsolatedConformances"),
		.enableUpcomingFeature("InternalImportsByDefault"),
		.enableUpcomingFeature("MemberImportVisibility"),
		.enableUpcomingFeature("NonisolatedNonsendingByDefault"),
		.treatAllWarnings(as: .error),
	])
}
