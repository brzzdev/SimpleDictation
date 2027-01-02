// swiftformat:disable acronyms
import ProjectDescription

let appName = "SimpleDictation"
let bundleID = "dev.brzz.SimpleDictation"
// From the environment, so no personal team is committed.
let developmentTeam = Environment.developmentTeam.getString(default: "")

var signingSettings: SettingsDictionary = [
	"AD_HOC_CODE_SIGNING_ALLOWED": "NO",
	// Blank, or Tuist's default makes actool warn about a missing AccentColor asset.
	"ASSETCATALOG_COMPILER_GLOBAL_ACCENT_COLOR_NAME": "",
	"CODE_SIGN_IDENTITY": "Developer ID Application",
	// Set too, or Tuist's ad-hoc default wins on macOS.
	"CODE_SIGN_IDENTITY[sdk=macosx*]": "Developer ID Application",
	"CODE_SIGN_STYLE": "Manual",
]
if !developmentTeam.isEmpty {
	signingSettings["DEVELOPMENT_TEAM"] = .string(developmentTeam)
}

let project = Project(
	name: appName,
	packages: [
		.package(path: "."),
	],
	settings: .settings(
		base: [
			"CURRENT_PROJECT_VERSION": "0",
			"ENABLE_HARDENED_RUNTIME": "YES",
			"GCC_TREAT_WARNINGS_AS_ERRORS": "YES",
			"MARKETING_VERSION": "0.0.0",
			"SWIFT_TREAT_WARNINGS_AS_ERRORS": "YES",
			"SWIFT_VERSION": "6.0",
		],
	),
	targets: [
		.target(
			name: appName,
			destinations: .macOS,
			product: .app,
			bundleId: bundleID,
			deploymentTargets: .macOS("27.0"),
			// Spelled out, since Tuist's default names a main storyboard that `extendingDefault` can't
			// remove.
			infoPlist: .dictionary([
				"CFBundleDevelopmentRegion": "$(DEVELOPMENT_LANGUAGE)",
				"CFBundleDisplayName": "$(PRODUCT_NAME)",
				"CFBundleExecutable": "$(EXECUTABLE_NAME)",
				"CFBundleIdentifier": "$(PRODUCT_BUNDLE_IDENTIFIER)",
				"CFBundleInfoDictionaryVersion": "6.0",
				"CFBundleName": "$(PRODUCT_NAME)",
				"CFBundlePackageType": "APPL",
				"CFBundleShortVersionString": "$(MARKETING_VERSION)",
				"CFBundleVersion": "$(CURRENT_PROJECT_VERSION)",
				"LSApplicationCategoryType": "public.app-category.productivity",
				"LSMinimumSystemVersion": "$(MACOSX_DEPLOYMENT_TARGET)",
				"LSUIElement": true,
				"NSPrincipalClass": "NSApplication",
			]),
			sources: ["AppHost/**"],
			entitlements: .file(path: "AppHost/SimpleDictation.entitlements"),
			dependencies: [
				.package(product: "App"),
			],
			settings: .settings(
				base: signingSettings,
				configurations: [
					.debug(
						name: .debug,
						settings: [
							"PRODUCT_BUNDLE_IDENTIFIER": "\(bundleID).debug",
							"PRODUCT_NAME": "\(appName) Debug",
						],
					),
					.release(
						name: .release,
						settings: [
							// Otherwise a build outside an archive lets a debugger attach.
							"CODE_SIGN_INJECT_BASE_ENTITLEMENTS": "NO",
						],
					),
				],
			),
		),
	],
	schemes: [
		.scheme(
			name: appName,
			shared: true,
			buildAction: .buildAction(targets: [.target(appName)]),
			testAction: .testPlans(["SimpleDictation.xctestplan"]),
			runAction: .runAction(executable: .target(appName)),
		),
	],
)
