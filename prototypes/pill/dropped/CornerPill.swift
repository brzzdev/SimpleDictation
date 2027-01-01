import AppKit

/// C: a glass card under the menu bar, where macOS shows volume and notifications. It says everything in words.
final class CornerPill: Pill {
	var onButton: (() -> Void)?

	private let canvas = NSSize(width: 360, height: 220)
	private let cardWidth: CGFloat = 300
	private let card = NSGlassEffectView()
	private let content = NSView()
	private let elapsed = makeLabel(size: 12, weight: .regular, color: .secondaryLabelColor)
	private let glyph = StatusGlyph()
	private let liveLabel = makeLabel(size: 13, weight: .regular, lines: 3)
	private let meter = LevelView(style: .meter, count: 1, size: NSSize(width: 268, height: 6))
	private let panel: PillPanel
	private let title = makeLabel(size: 13, weight: .semibold)
	private var liveText = ""
	private var stack = NSStackView()
	private var state: PillState?
	private var timer: Timer?

	init() {
		panel = PillPanel(size: canvas)
		let root = NSView(frame: NSRect(origin: .zero, size: canvas))
		card.contentView = content
		card.cornerRadius = 20
		card.frame = frame(height: 60)
		elapsed.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
		root.addSubview(card)
		panel.contentView = root
	}

	func render(_ state: PillState?) {
		timer?.invalidate()
		guard let state else {
			self.state = nil
			liveText = ""
			return panel.leave {}
		}
		let isFresh = self.state == nil
		if state.phase == .recording, self.state?.phase != .recording { liveText = "" }
		self.state = state
		panel.appearance = Look.resolved()
		panel.ignoresMouseEvents = state.phase.message?.button == nil
		meter.reset(listening: state.phase == .recording)
		glyph.show(state.phase)
		tick()
		if state.phase == .recording {
			timer = .scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
				MainActor.assumeIsolated { self?.tick() }
			}
		}
		layout(animated: !isFresh)
		let screen = NSScreen.main!.visibleFrame
		panel.enter(
			at: NSRect(
				x: screen.maxX - 12 - cardWidth - (canvas.width - cardWidth) / 2, y: screen.maxY - canvas.height + 12,
				width: canvas.width, height: canvas.height),
			from: 8)
	}

	func setLevel(_ level: Float) { meter.push(level) }

	func setLiveText(_ text: String) {
		guard state?.phase == .recording, !text.isEmpty else { return }
		let lines = liveLabel.stringValue.count
		liveText = text
		liveLabel.showTail(of: text, width: 268, lines: 3)
		if lines == 0 || stack.fittingSize.height + 28 != card.frame.height { layout(animated: true) }
	}

	private func tick() {
		guard let state else { return }
		elapsed.stringValue = Duration.seconds(Date.now.timeIntervalSince(state.startedAt))
			.formatted(.time(pattern: .minuteSecond))
	}

	private func layout(animated: Bool) {
		guard let state else { return }
		stack.removeFromSuperview()
		let heading = NSStackView(views: [glyph, title, NSView(), elapsed])
		heading.spacing = 6
		elapsed.isHidden = state.phase.message != nil
		var rows: [NSView] = [heading]
		if let message = state.phase.message {
			title.stringValue = message.title
			let detail = makeLabel(
				message.detail, size: 12, weight: .regular, color: .secondaryLabelColor, lines: 2)
			detail.preferredMaxLayoutWidth = 268
			rows.append(detail)
			if let button = message.button {
				rows.append(NSStackView(views: [NSView(), PillButton(button) { [weak self] in self?.onButton?() }]))
			}
		} else {
			title.stringValue = state.phase == .recording ? "Listening" : "Transcribing"
			rows.append(meter)
			if !liveText.isEmpty {
				liveLabel.showTail(of: liveText, width: 268, lines: 3)
				liveLabel.preferredMaxLayoutWidth = 268
				rows.append(liveLabel)
			} else {
				liveLabel.stringValue = ""
			}
		}
		if state.earlier > 0 {
			let spinner = StatusGlyph()
			spinner.spin()
			let note = makeLabel("Earlier Dictation still transcribing", size: 12, weight: .regular, color: .secondaryLabelColor)
			rows.append(NSStackView(views: [spinner, note]))
		}
		stack = NSStackView(views: rows)
		stack.alignment = .leading
		stack.orientation = .vertical
		stack.spacing = 8
		stack.translatesAutoresizingMaskIntoConstraints = false
		content.addSubview(stack)
		NSLayoutConstraint.activate(
			rows.map { $0.widthAnchor.constraint(equalToConstant: 268) } + [
				stack.centerXAnchor.constraint(equalTo: content.centerXAnchor),
				stack.topAnchor.constraint(equalTo: content.topAnchor, constant: 14),
			])
		resize(card, to: frame(height: stack.fittingSize.height + 28), animated: animated)
	}

	private func frame(height: CGFloat) -> NSRect {
		NSRect(x: (canvas.width - cardWidth) / 2, y: canvas.height - 20 - height, width: cardWidth, height: height)
	}
}
