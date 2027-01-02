import AppFeature
import AppKit
import ComposableArchitecture
import Testing

@MainActor
struct MenuTests {
	@Test(.timeLimit(.minutes(1)))
	func `choosing Quit SimpleDictation quits the app`() async throws {
		// A menu sends its actions through the application, which doesn't exist until asked for.
		_ = NSApplication.shared
		let (quits, quit) = AsyncStream<Void>.makeStream()
		let controller = MenuController(
			store: Store(initialState: Root.State()) {
				Root()
					.environment(\.quit) { quit.yield() }
			},
		)
		let item = try #require(controller.menu.item(withTitle: "Quit SimpleDictation"))

		controller.menu.performActionForItem(at: controller.menu.index(of: item))

		for await _ in quits {
			break
		}
	}
}
