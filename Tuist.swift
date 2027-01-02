import ProjectDescription

// Keep in step with `package_flags` in the justfile.
let tuist = Tuist(
	project: .tuist(
		generationOptions: .options(
			additionalPackageResolutionArguments: [
				"-clonedSourcePackagesDirPath",
				".build/xcode/SourcePackages",
				"-disableAutomaticPackageResolution",
				"-onlyUsePackageVersionsFromResolvedFile",
			],
			warningsAsErrors: .all,
			onOutdatedDependencies: .fail,
		),
	),
)
