import AppKit

enum Phase: Equatable {
	case copied(reason: String)
	case failed
	case microphoneOff
	case nothingHeard
	case recording
	case stoppedAtLimit
	case transcribing

	var message: (symbol: String, title: String, detail: String, button: String?)? {
		switch self {
		case let .copied(reason): ("doc.on.clipboard", "Copied", reason, nil)
		case .failed:
			("exclamationmark.triangle.fill", "Couldn’t transcribe", "Your recording is kept until it works.", "Try Again")
		case .microphoneOff:
			("mic.slash.fill", "Microphone is off", "SimpleDictation can’t hear you.", "Open Settings")
		case .nothingHeard: ("waveform.slash", "Nothing heard", "Your clipboard hasn’t changed.", nil)
		case .stoppedAtLimit: ("doc.on.clipboard", "Stopped at 30 minutes and copied", "", nil)
		case .recording, .transcribing: nil
		}
	}
}

struct PillState: Equatable {
	var earlier = 0
	var phase: Phase
	var stoppedAt = Date.now
}

enum Look {
	static var appearance: NSAppearance.Name?
	static var increaseContrast = false
	static var reduceMotion = false

	static var isContrastIncreased: Bool {
		increaseContrast || NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
	}
	static var isMotionReduced: Bool {
		reduceMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
	}
	static func resolved(dark: Bool? = nil) -> NSAppearance? {
		let isDark = dark ?? (NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua)
		guard isContrastIncreased else {
			return dark == nil ? appearance.flatMap(NSAppearance.init(named:)) : NSAppearance(named: .darkAqua)
		}
		let wantsDark = dark ?? appearance.map { $0 == .darkAqua } ?? isDark
		return NSAppearance(named: wantsDark ? .accessibilityHighContrastDarkAqua : .accessibilityHighContrastAqua)
	}
}

@MainActor protocol Pill: AnyObject, Sendable {
	var onButton: (() -> Void)? { get set }
	func render(_ state: PillState?)
	func setLevel(_ level: Float)
	func contains(_ point: NSPoint) -> Bool
	func setReachable(_ isReachable: Bool)
	/// Seconds left before the limit, shown only in the last minute.
	func setRemaining(_ seconds: Int)
}

final class PillPanel: NSPanel {
	var isLeaving = false

	init(size: NSSize) {
		super.init(
			contentRect: NSRect(origin: .zero, size: size),
			styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
		animationBehavior = .none
		backgroundColor = .clear
		collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
		hasShadow = false
		hidesOnDeactivate = false
		isOpaque = false
		isReleasedWhenClosed = false
		level = .statusBar
		alphaValue = 0
	}

	override var canBecomeKey: Bool { false }
	override var canBecomeMain: Bool { false }
	override func constrainFrameRect(_ frame: NSRect, to _: NSScreen?) -> NSRect { frame }

	func enter(at frame: NSRect, from offset: CGFloat) {
		appearance = appearance ?? Look.resolved()
		let isArriving = !isVisible || isLeaving
		isLeaving = false
		guard isArriving else { return setFrame(frame, display: true) }
		setFrame(Look.isMotionReduced ? frame : frame.offsetBy(dx: 0, dy: offset), display: true)
		orderFrontRegardless()
		NSAnimationContext.runAnimationGroup { context in
			context.duration = 0.18
			context.timingFunction = .settle
			animator().alphaValue = 1
			animator().setFrame(frame, display: true)
		}
	}

	func leave(then completion: @escaping () -> Void) {
		guard isVisible, !isLeaving else { return }
		isLeaving = true
		NSAnimationContext.runAnimationGroup { context in
			context.duration = 0.15
			animator().alphaValue = 0
		} completionHandler: { [weak self] in
			guard let self, isLeaving else { return }
			isLeaving = false
			orderOut(nil)
			completion()
		}
	}
}

extension CAMediaTimingFunction {
	static let settle = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.3, 1)
}

@MainActor func resize(_ view: NSView, to frame: NSRect, animated: Bool) {
	guard animated, !Look.isMotionReduced else {
		view.frame = frame
		return
	}
	NSAnimationContext.runAnimationGroup { context in
		context.duration = 0.25
		context.timingFunction = .settle
		view.animator().frame = frame
	}
}

final class LevelView: NSView {
	enum Style { case bars, history, meter }

	private let style: Style
	private var levels: [Float]
	private var isListening = true

	init(style: Style, count: Int, size: NSSize) {
		self.style = style
		levels = Array(repeating: 0, count: count)
		super.init(frame: NSRect(origin: .zero, size: size))
		widthAnchor.constraint(equalToConstant: size.width).isActive = true
		heightAnchor.constraint(equalToConstant: size.height).isActive = true
		setAccessibilityElement(false)
	}

	required init?(coder _: NSCoder) { fatalError() }

	func reset(listening: Bool) {
		isListening = listening
		if !listening { levels = levels.map { _ in 0 } }
		needsDisplay = true
	}

	func push(_ level: Float) {
		guard isListening else { return }
		switch style {
		case .history: levels = levels.dropFirst() + [level]
		case .bars:
			let middle = Float(levels.count - 1) / 2
			levels = levels.indices.map { index in
				let falloff = 1 - abs(Float(index) - middle) / (middle + 1) * 0.6
				return level * falloff * Float.random(in: 0.75...1)
			}
		case .meter: levels = [level]
		}
		needsDisplay = true
	}

	override func draw(_: NSRect) {
		let ink = NSColor.labelColor
		if style == .meter || Look.isMotionReduced { return drawMeter(ink) }
		let pitch = bounds.width / CGFloat(levels.count)
		let width = max(2, pitch * 0.55)
		(isListening ? ink : ink.withAlphaComponent(0.35)).setFill()
		for (index, level) in levels.enumerated() {
			let height = max(width, bounds.height * CGFloat(level))
			let bar = NSRect(
				x: pitch * (CGFloat(index) + 0.5) - width / 2, y: bounds.midY - height / 2, width: width, height: height)
			NSBezierPath(roundedRect: bar, xRadius: width / 2, yRadius: width / 2).fill()
		}
	}

	private func drawMeter(_ ink: NSColor) {
		let height = min(6, bounds.height)
		let track = NSRect(x: 0, y: bounds.midY - height / 2, width: bounds.width, height: height)
		ink.withAlphaComponent(Look.isContrastIncreased ? 0.35 : 0.15).setFill()
		NSBezierPath(roundedRect: track, xRadius: height / 2, yRadius: height / 2).fill()
		guard isListening, let level = levels.last else { return }
		var fill = track
		fill.size.width = max(height, track.width * CGFloat(level))
		ink.setFill()
		NSBezierPath(roundedRect: fill, xRadius: height / 2, yRadius: height / 2).fill()
	}
}

final class StatusGlyph: NSView {
	private let image = NSImageView()
	private let spinner = NSProgressIndicator()
	private var pending: DispatchWorkItem?

	init() {
		super.init(frame: .zero)
		spinner.controlSize = .small
		spinner.isDisplayedWhenStopped = false
		spinner.style = .spinning
		for view in [image, spinner] {
			view.translatesAutoresizingMaskIntoConstraints = false
			addSubview(view)
			view.centerXAnchor.constraint(equalTo: centerXAnchor).isActive = true
			view.centerYAnchor.constraint(equalTo: centerYAnchor).isActive = true
		}
		widthAnchor.constraint(equalToConstant: 18).isActive = true
		heightAnchor.constraint(equalToConstant: 18).isActive = true
	}

	required init?(coder _: NSCoder) { fatalError() }

	func show(_ state: PillState) {
		let phase = state.phase
		pending?.cancel()
		spinner.stopAnimation(nil)
		image.alphaValue = 1
		switch phase {
		case .recording: symbol("mic.fill", .systemRed)
		case .transcribing:
			let wait = 0.3 - Date.now.timeIntervalSince(state.stoppedAt)
			guard wait > 0 else { return spin() }
			symbol("mic.fill", .secondaryLabelColor)
			let work = DispatchWorkItem { [weak self] in self?.spin() }
			pending = work
			DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
		default: symbol(phase.message!.symbol, phase == .failed ? .systemYellow : .labelColor)
		}
	}

	func spin() {
		image.alphaValue = 0
		spinner.startAnimation(nil)
	}

	private func symbol(_ name: String, _ color: NSColor) {
		image.contentTintColor = color
		image.image = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
			.withSymbolConfiguration(.init(pointSize: 14, weight: .semibold))
	}
}

final class PillButton: NSButton {
	private var action_: (() -> Void)?

	convenience init(_ title: String, onPress: @escaping () -> Void) {
		self.init(title: title, target: nil, action: nil)
		action_ = onPress
		bezelStyle = .push
		controlSize = .regular
		target = self
		action = #selector(pressed)
	}

	override func acceptsFirstMouse(for _: NSEvent?) -> Bool { true }
	@objc private func pressed() { action_?() }
}

@MainActor func makeLabel(
	_ text: String = "", size: CGFloat = 13, weight: NSFont.Weight = .medium,
	color: NSColor = .labelColor, lines: Int = 1, truncating: NSLineBreakMode = .byTruncatingTail
) -> NSTextField {
	let label = lines == 1 ? NSTextField(labelWithString: text) : NSTextField(wrappingLabelWithString: text)
	label.font = .systemFont(ofSize: size, weight: weight)
	label.isSelectable = false
	label.maximumNumberOfLines = lines
	label.textColor = color
	if lines == 1 { label.lineBreakMode = truncating }
	return label
}

@MainActor func makeCountdown() -> NSTextField {
	let label = makeLabel()
	label.font = .monospacedDigitSystemFont(ofSize: 13, weight: .semibold)
	return label
}

func countdown(_ seconds: Int) -> String {
	Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
}

extension NSWindow.Level {
	static let belowDock = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.dockWindow)) - 1)
}
