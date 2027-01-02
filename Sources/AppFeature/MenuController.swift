public import AppKit
public import ComposableArchitecture

@MainActor
public final class MenuController: NSObject {
	public let menu = NSMenu()

	private let store: StoreOf<Root>

	public init(store: StoreOf<Root>) {
		self.store = store
		super.init()
		let quitItem = NSMenuItem(
			title: "Quit SimpleDictation",
			action: #selector(quitMenuItemTapped),
			keyEquivalent: "q",
		)
		quitItem.target = self
		menu.items = [quitItem]
	}

	@objc
	private func quitMenuItemTapped() {
		store.send(.quitMenuItemTapped)
	}
}
