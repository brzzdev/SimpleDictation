import AppKit

/// One glass capsule, whose width is its state. A puts it near the bottom, and B uses it at the top when there is no notch.
final class CapsulePill: Pill {
	enum Edge { case bottom, top }

	static var gapBelow: CGFloat = 40
	var onButton: (() -> Void)?

	private let height: CGFloat = 40
	private let canvas = NSSize(width: 480, height: 88)
	private let capsule = NSGlassEffectView()
	private let content = NSView()
	private let earlierCapsule = NSGlassEffectView()
	private let clock = makeCountdown()
	private let edge: Edge
	private let glyph = StatusGlyph()
	private let label = makeLabel()
	private let panel: PillPanel
	private let waveform = LevelView(style: .history, count: 22, size: NSSize(width: 88, height: 20))
	private var stack = NSStackView()
	private var stage = Stage.current
	private var state: PillState?

	init(edge: Edge) {
		self.edge = edge
		panel = PillPanel(size: canvas)
		panel.level = .belowDock
		let container = NSGlassEffectContainerView(frame: NSRect(origin: .zero, size: canvas))
		let root = NSView(frame: container.bounds)
		container.contentView = root
		container.spacing = 6
		capsule.contentView = content
		capsule.cornerRadius = height / 2
		capsule.frame = frame(width: height)
		let spinner = StatusGlyph()
		spinner.spin()
		let holder = NSView()
		spinner.translatesAutoresizingMaskIntoConstraints = false
		holder.addSubview(spinner)
		spinner.centerXAnchor.constraint(equalTo: holder.centerXAnchor).isActive = true
		spinner.centerYAnchor.constraint(equalTo: holder.centerYAnchor).isActive = true
		earlierCapsule.contentView = holder
		earlierCapsule.cornerRadius = height / 2
		root.addSubview(earlierCapsule)
		root.addSubview(capsule)
		panel.contentView = container
	}

	func render(_ state: PillState?) {
		guard let state else {
			self.state = nil
			return panel.leave {}
		}
		let isFresh = self.state == nil
		if isFresh { stage = .current }
		self.state = state
		clock.stringValue = ""
		panel.appearance = Look.resolved()
		panel.ignoresMouseEvents = true
		waveform.reset(listening: state.phase == .recording)
		glyph.show(state)
		layout(animated: !isFresh)
		let visible = stage.visibleFrame
		let y = switch edge {
		case .bottom: max(visible.minY + 12, stage.frame.minY + Self.gapBelow)
		case .top: visible.maxY - 10 - height
		}
		panel.enter(
			at: NSRect(
				x: visible.midX - canvas.width / 2, y: y - (canvas.height - height) / 2,
				width: canvas.width, height: canvas.height),
			from: edge == .bottom ? -8 : 8)
	}

	func contains(_ point: NSPoint) -> Bool { panel.convertToScreen(capsule.frame).contains(point) }
	func setLevel(_ level: Float) { waveform.push(level) }
	func setRemaining(_ seconds: Int) {
		let isNew = clock.stringValue.isEmpty
		clock.stringValue = countdown(seconds)
		if isNew { layout(animated: true) }
	}
	func setReachable(_ isReachable: Bool) { panel.ignoresMouseEvents = !isReachable }

	private func layout(animated: Bool) {
		guard let state else { return }
		stack.removeFromSuperview()
		var views: [NSView] = [glyph]
		if let message = state.phase.message {
			label.stringValue = message.title
			views.append(label)
			if let button = message.button { views.append(PillButton(button) { [weak self] in self?.onButton?() }) }
		} else {
			views.append(waveform)
			if !clock.stringValue.isEmpty { views.append(clock) }
		}
		stack = NSStackView(views: views)
		stack.spacing = 8
		stack.translatesAutoresizingMaskIntoConstraints = false
		content.addSubview(stack)
		stack.centerXAnchor.constraint(equalTo: content.centerXAnchor).isActive = true
		stack.centerYAnchor.constraint(equalTo: content.centerYAnchor).isActive = true
		let hasButton = state.phase.message?.button != nil
		let target = frame(width: stack.fittingSize.width + (hasButton ? 26 : 32))
		resize(capsule, to: target, animated: animated)
		earlierCapsule.isHidden = state.earlier == 0
		resize(
			earlierCapsule,
			to: NSRect(x: target.minX - height - 8, y: target.minY, width: height, height: height), animated: animated)
	}

	private func frame(width: CGFloat) -> NSRect {
		NSRect(x: (canvas.width - width) / 2, y: (canvas.height - height) / 2, width: width, height: height)
	}
}
