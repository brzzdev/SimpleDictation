import AppKit

/// The notch grows: status either side of the camera, words below it. Without a notch, it is a tab on the top edge.
final class NotchPill: Pill {
	var onButton: (() -> Void)?

	private let canvas = NSSize(width: 480, height: 120)
	private let ear: CGFloat = 46
	private let bars = LevelView(style: .bars, count: 5, size: NSSize(width: 22, height: 16))
	private let below = NSView()
	private let clock = makeCountdown()
	private let earlierGlyph = StatusGlyph()
	private let glyph = StatusGlyph()
	private let panel: PillPanel
	private let shape = NSView()
	private var stage = Stage.current
	private var state: PillState?

	init() {
		panel = PillPanel(size: canvas)
		let root = NSView(frame: NSRect(origin: .zero, size: canvas))
		shape.wantsLayer = true
		shape.layer?.backgroundColor = .black
		shape.layer?.cornerCurve = .continuous
		shape.layer?.cornerRadius = 12
		shape.layer?.maskedCorners = [.layerMinXMinYCorner, .layerMaxXMinYCorner]
		shape.layer?.masksToBounds = true
		for view in [glyph, bars, clock, earlierGlyph, below] as [NSView] {
			view.translatesAutoresizingMaskIntoConstraints = true
			shape.addSubview(view)
		}
		earlierGlyph.spin()
		root.addSubview(shape)
		panel.contentView = root
	}

	func render(_ state: PillState?) {
		guard let state else {
			self.state = nil
			if !Look.isMotionReduced { resize(shape, to: resting, animated: true) }
			return panel.leave {}
		}
		let isFresh = self.state == nil
		if isFresh { stage = .current }
		self.state = state
		panel.appearance = Look.resolved(dark: true)
		shape.layer?.borderColor = .white
		shape.layer?.borderWidth = Look.isContrastIncreased ? 1 : 0
		panel.ignoresMouseEvents = true
		bars.reset(listening: state.phase == .recording)
		bars.isHidden = state.phase.message != nil
		clock.isHidden = true
		glyph.show(state)
		earlierGlyph.isHidden = state.earlier == 0
		if isFresh { shape.frame = resting }
		panel.enter(
			at: NSRect(
				x: stage.frame.midX - canvas.width / 2, y: stage.frame.maxY - canvas.height,
				width: canvas.width, height: canvas.height),
			from: 0)
		layout()
	}

	func contains(_ point: NSPoint) -> Bool { panel.convertToScreen(shape.frame).contains(point) }
	func setLevel(_ level: Float) { bars.push(level) }
	func setRemaining(_ seconds: Int) {
		bars.isHidden = true
		clock.isHidden = false
		clock.stringValue = countdown(seconds)
		clock.sizeToFit()
	}
	func setReachable(_ isReachable: Bool) { panel.ignoresMouseEvents = !isReachable }

	private var rowHeight: CGFloat { stage.notch?.height ?? stage.menuBarHeight }
	private var resting: NSRect {
		stage.notch.map { top(width: $0.width, height: $0.height) } ?? top(width: 90, height: 2)
	}

	private func layout() {
		guard let state else { return }
		let gap = stage.notch?.width ?? 20
		let sides: CGFloat = state.earlier > 0 ? 2 : 1
		var width = gap + ear * 2 * sides
		var extra: CGFloat = 0
		below.subviews.forEach { $0.removeFromSuperview() }
		var isInline = false
		if let message = state.phase.message {
			let button = message.button.map { PillButton($0) { [weak self] in self?.onButton?() } }
			let row = NSStackView(views: [makeLabel(message.title)] + [button].compactMap(\.self))
			row.spacing = 12
			let size = row.fittingSize
			isInline = stage.notch == nil
			extra = isInline ? max(0, (button == nil ? 32 : 42) - rowHeight) : (button == nil ? 32 : 42)
			width = isInline ? size.width + 62 : max(width, size.width + 40)
			let area = isInline ? rowHeight + extra : extra
			row.translatesAutoresizingMaskIntoConstraints = true
			row.frame = NSRect(
				x: isInline ? 42 : (width - size.width) / 2, y: (area - size.height) / 2 + (isInline ? 0 : 3),
				width: size.width, height: size.height)
			below.addSubview(row)
			below.frame = NSRect(x: 0, y: 0, width: width, height: area)
		}
		let middle = isInline ? (rowHeight + extra) / 2 : extra + rowHeight / 2
		let left = (width - gap) / 2
		glyph.frame = NSRect(x: isInline ? 16 : left - 32, y: middle - 9, width: 18, height: 18)
		earlierGlyph.frame = NSRect(x: left - 64, y: middle - 9, width: 18, height: 18)
		bars.frame = NSRect(x: width - left + 12, y: middle - 8, width: 22, height: 16)
		clock.frame = NSRect(x: width - left + 8, y: middle - 8, width: 34, height: 16)
		resize(shape, to: top(width: width, height: rowHeight + extra), animated: true)
	}

	private func top(width: CGFloat, height: CGFloat) -> NSRect {
		NSRect(x: (canvas.width - width) / 2, y: canvas.height - height, width: width, height: height)
	}
}
