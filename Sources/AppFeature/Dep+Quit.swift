import AppKit
public import ComposableArchitecture

extension FeatureEnvironmentValues {
	public var quit: @MainActor () -> Void {
		get { self[QuitKey.self] }
		set { self[QuitKey.self] = newValue }
	}
}

private enum QuitKey: FeatureEnvironmentKey {
	static var liveValue: @MainActor () -> Void {
		{ NSApplication.shared.terminate(nil) }
	}
}
