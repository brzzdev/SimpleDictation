import App
import AppKit

@main
enum AppDriver {
	@MainActor
	static func main() {
		let delegate = AppDelegate()
		// The application holds its delegate weakly.
		withExtendedLifetime(delegate) {
			NSApplication.shared.delegate = delegate
			NSApplication.shared.run()
		}
	}
}
