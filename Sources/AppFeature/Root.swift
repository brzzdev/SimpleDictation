public import ComposableArchitecture

@Feature
public struct Root {
	public struct State {
		public init() {}
	}

	public enum Action {
		case quitMenuItemTapped
	}

	@FeatureEnvironment(\.quit) var quit

	public var body: some Feature {
		Update { _, action in
			switch action {
			case .quitMenuItemTapped:
				store.addTask { await quit() }
			}
		}
	}

	public init() {}
}
