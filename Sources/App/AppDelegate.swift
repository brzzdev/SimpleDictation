import AppFeature
public import AppKit
import ComposableArchitecture

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
	private var menuController: MenuController?
	private var statusItem: NSStatusItem?

	public func applicationDidFinishLaunching(_: Notification) {
		let menuController = MenuController(
			store: Store(initialState: Root.State()) {
				Root()
			},
		)
		let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
		statusItem.button?.image = NSImage(
			systemSymbolName: "waveform",
			accessibilityDescription: "SimpleDictation",
		)
		statusItem.menu = menuController.menu
		self.menuController = menuController
		self.statusItem = statusItem
	}
}
