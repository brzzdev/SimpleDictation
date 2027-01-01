import AppKit

/// Where a Pill is laid out: the real screen, or a drawing of one this Mac doesn't have.
struct Stage {
	var frame: NSRect
	var notch: NSSize?
	var visibleFrame: NSRect

	@MainActor static var pretend: Stage?

	@MainActor static var real: Stage {
		let screen = NSScreen.main!
		var notch: NSSize?
		if let left = screen.auxiliaryTopLeftArea, let right = screen.auxiliaryTopRightArea {
			notch = NSSize(width: right.minX - left.maxX, height: screen.safeAreaInsets.top)
		}
		return Stage(frame: screen.frame, notch: notch, visibleFrame: screen.visibleFrame)
	}

	@MainActor static var current: Stage { pretend ?? real }
	var menuBarHeight: CGFloat { max(24, frame.maxY - visibleFrame.maxY) }
}

/// A drawing of a screen with or without a notch, for trying Pills this Mac's own screen can't show.
final class PretendScreen: NSPanel {
	private let hasNotch: Bool

	init(hasNotch: Bool) {
		self.hasNotch = hasNotch
		let screen = NSScreen.main!.visibleFrame
		let size = NSSize(width: min(1000, screen.width - 24), height: min(560, screen.height - 60))
		super.init(
			contentRect: NSRect(
				x: screen.maxX - size.width - 12, y: screen.midY - size.height / 2, width: size.width, height: size.height),
			styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
		animationBehavior = .none
		contentView = Drawing(hasNotch: hasNotch)
		hidesOnDeactivate = false
		isReleasedWhenClosed = false
		level = .floating
	}

	override var canBecomeKey: Bool { false }

	var stage: Stage {
		let menuBar: CGFloat = hasNotch ? 32 : 24
		var visible = frame
		visible.size.height -= menuBar
		return Stage(frame: frame, notch: hasNotch ? NSSize(width: 185, height: 32) : nil, visibleFrame: visible)
	}

	private final class Drawing: NSView {
		let hasNotch: Bool

		init(hasNotch: Bool) {
			self.hasNotch = hasNotch
			super.init(frame: .zero)
		}

		required init?(coder _: NSCoder) { fatalError() }

		override func draw(_: NSRect) {
			NSGradient(colors: [
				NSColor(red: 0.16, green: 0.36, blue: 0.66, alpha: 1), NSColor(red: 0.55, green: 0.42, blue: 0.68, alpha: 1),
				NSColor(red: 0.93, green: 0.62, blue: 0.5, alpha: 1),
			])!.draw(in: bounds, angle: -60)
			let barHeight: CGFloat = hasNotch ? 32 : 24
			let bar = NSRect(x: 0, y: bounds.maxY - barHeight, width: bounds.width, height: barHeight)
			NSColor.black.withAlphaComponent(0.18).setFill()
			bar.fill(using: .sourceOver)
			let baseline = bar.midY - 8
			text("Notes   File   Edit   Format   View   Window   Help", at: NSPoint(x: 18, y: baseline), .white, 13)
			text("Fri 1 Jan  14:20", at: NSPoint(x: bounds.maxX - 118, y: baseline), .white, 13)

			let window = NSRect(x: 130, y: 46, width: bounds.width - 260, height: bounds.height - 110)
			NSColor.textBackgroundColor.setFill()
			NSBezierPath(roundedRect: window, xRadius: 14, yRadius: 14).fill()
			text("Order notes", at: NSPoint(x: window.minX + 28, y: window.maxY - 54), .labelColor, 20, .bold)
			let lines = Array(repeating: "The grey version costs more than we planned, so I have asked for another quote before we order.", count: 14)
			for (index, line) in lines.enumerated() {
				let y = window.maxY - 88 - CGFloat(index) * 26
				guard y > window.minY + 10 else { break }
				text(line, at: NSPoint(x: window.minX + 28, y: y), .secondaryLabelColor, 14)
			}
			guard hasNotch else { return }
			NSColor.black.setFill()
			let notch = NSRect(x: bounds.midX - 92.5, y: bounds.maxY - 32, width: 185, height: 40)
			NSBezierPath(roundedRect: notch, xRadius: 9, yRadius: 9).fill()
		}

		private func text(
			_ string: String, at point: NSPoint, _ color: NSColor, _ size: CGFloat, _ weight: NSFont.Weight = .regular
		) {
			(string as NSString).draw(
				at: point, withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
		}
	}
}
