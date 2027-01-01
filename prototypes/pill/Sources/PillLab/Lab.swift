import AppKit
import AVFoundation
import Carbon

enum HotKey: UInt32, CaseIterable {
	case hold = 1
	case toggle
	case capsule
	case notch
	case tab
	case topCapsule
	case escape

	var keyCode: Int {
		switch self {
		case .capsule: kVK_ANSI_1
		case .escape: kVK_Escape
		case .hold: kVK_ANSI_D
		case .notch: kVK_ANSI_2
		case .tab: kVK_ANSI_3
		case .toggle: kVK_ANSI_T
		case .topCapsule: kVK_ANSI_4
		}
	}
}

enum Outcome: Int, CaseIterable {
	case inserted
	case copied
	case failed

	var title: String {
		switch self {
		case .copied: "Copied"
		case .failed: "Failed"
		case .inserted: "Inserted"
		}
	}
}

enum Frozen: String, CaseIterable {
	case nothing = "Nothing, follow my voice"
	case recording = "Recording"
	case countdown = "Recording, last minute"
	case overlap = "Recording over an earlier one"
	case transcribing = "Transcribing"
	case copied = "Copied"
	case limit = "Stopped at 30 minutes"
	case failed = "Failed"
	case nothingHeard = "Nothing heard"
	case microphoneOff = "Microphone off"
}

@MainActor final class Lab: NSObject, NSApplicationDelegate {
	static let names = ["A  Capsule", "B  Notch", "B  Tab", "B  Capsule"]
	/// Whether each Pill needs a notch to be seen. Nil takes either.
	static let needsNotch: [Bool?] = [nil, true, false, false]

	private let arguments = CommandLine.arguments
	private let microphone = Microphone()
	private let speech = Speech()
	private var pills: [Pill] = []
	private var pretendScreen: PretendScreen?
	private var variant = 0

	private var waiting: [Phase] = []
	private var demo: Timer?
	private var hotKeys: [HotKey: EventHotKeyRef] = [:]
	private var message: Phase?
	private var messageTimer: Timer?
	private var pending: [Dictation] = []
	private var recording: Dictation?
	private var showsRecording = false
	private var startedBy: HotKey?
	private var level: Float = 0

	private let contrast = NSButton(checkboxWithTitle: "Increase Contrast", target: nil, action: nil)
	private let delay = NSPopUpButton()
	private let freeze = NSPopUpButton()
	private let isMicrophoneOff = NSButton(checkboxWithTitle: "Microphone refused", target: nil, action: nil)
	private let gap = NSPopUpButton()
	private let motion = NSButton(checkboxWithTitle: "Reduce Motion", target: nil, action: nil)
	private let outcome = NSPopUpButton()
	private let panel = NSPanel(
		contentRect: .zero, styleMask: [.titled, .nonactivatingPanel, .utilityWindow], backing: .buffered, defer: false)
	private let picker = NSSegmentedControl(labels: Lab.names, trackingMode: .selectOne, target: nil, action: nil)
	private let status = makeLabel("Loading Parakeet…", size: 11, weight: .regular, color: .secondaryLabelColor)
	private let theme = NSPopUpButton()
	private let transcript = makeLabel("", size: 12, weight: .regular, lines: 5)

	private func argument(_ name: String) -> String? {
		arguments.firstIndex(of: "--" + name).flatMap { arguments.indices.contains($0 + 1) ? arguments[$0 + 1] : nil }
	}

	func applicationDidFinishLaunching(_: Notification) {
		pills = [CapsulePill(edge: .bottom), NotchPill(), NotchPill(), CapsulePill(edge: .top)]
		for pill in pills { pill.onButton = { [weak self] in self?.pillButtonPressed() } }
		buildPanel()
		installHotKeys()
		speech.load(argument("model") ?? Bundle.main.object(forInfoDictionaryKey: "ModelPath") as? String ?? "") {
			[weak self] in self?.status.stringValue = $0
		}
		select(argument("variant").flatMap(Int.init) ?? 0)
		contrast.state = arguments.contains("--contrast") ? .on : .off
		motion.state = arguments.contains("--still") ? .on : .off
		if let index = argument("outcome").flatMap(Int.init) { outcome.selectItem(at: index) }
		if let index = argument("delay").flatMap(Int.init) { delay.selectItem(at: index) }
		if let name = argument("theme").flatMap(Int.init) { theme.selectItem(at: name) }
		lookChanged()
		if let name = argument("freeze").flatMap(Frozen.init(rawValue:)) {
			freeze.selectItem(withTitle: name.rawValue)
			freezeChanged()
		}
	}

	// Panel

	private func buildPanel() {
		picker.selectedSegment = 0
		picker.target = self
		picker.action = #selector(variantPicked)
		gap.addItems(withTitles: ["24 points", "40 points", "64 points"])
		gap.selectItem(at: 1)
		delay.addItems(withTitles: ["As fast as it is", "1 second", "3 seconds", "10 seconds"])
		outcome.addItems(withTitles: Outcome.allCases.map(\.title))
		freeze.addItems(withTitles: Frozen.allCases.map(\.rawValue))
		freeze.target = self
		freeze.action = #selector(freezeChanged)
		theme.addItems(withTitles: ["Match the Mac", "Light", "Dark"])
		for control in [contrast, gap, motion, theme] as [NSControl] {
			control.target = self
			control.action = #selector(lookChanged)
		}
		transcript.preferredMaxLayoutWidth = 380
		status.widthAnchor.constraint(equalToConstant: 320).isActive = true
		transcript.widthAnchor.constraint(equalToConstant: 380).isActive = true
		transcript.heightAnchor.constraint(equalToConstant: 80).isActive = true
		let keys = makeLabel(
			"Hold ⌃⌥D to talk, or press ⌃⌥T to start and stop. Escape cancels.\n⌃⌥1 to ⌃⌥4 change the Pill.",
			size: 12, weight: .regular, color: .secondaryLabelColor, lines: 3)
		keys.preferredMaxLayoutWidth = 380
		let grid = NSGridView(views: [
			[makeLabel("Gap below A"), gap],
			[makeLabel("Transcribing takes"), delay],
			[makeLabel("Then it is"), outcome],
			[makeLabel("Hold on"), freeze],
			[makeLabel("Appearance"), theme],
			[makeLabel("Accessibility"), NSStackView(views: [motion, contrast])],
			[makeLabel("Permission"), isMicrophoneOff],
		])
		grid.column(at: 0).xPlacement = .trailing
		grid.rowSpacing = 8
		let quit = NSButton(title: "Quit", target: NSApp, action: #selector(NSApplication.terminate))
		let stack = NSStackView(views: [
			picker, keys, grid, makeLabel("Last Transcript"), transcript, NSStackView(views: [status, NSView(), quit]),
		])
		stack.alignment = .leading
		stack.edgeInsets = .init(top: 16, left: 16, bottom: 16, right: 16)
		stack.orientation = .vertical
		stack.spacing = 12
		panel.contentView = stack
		panel.becomesKeyOnlyIfNeeded = true
		panel.hidesOnDeactivate = false
		panel.isFloatingPanel = true
		panel.title = "Pill prototype"
		panel.setContentSize(stack.fittingSize)
		let screen = NSScreen.main!.visibleFrame
		panel.setFrameOrigin(NSPoint(x: screen.minX + 24, y: screen.midY - panel.frame.height / 2))
		if !arguments.contains("--no-panel") { panel.orderFrontRegardless() }
	}

	@objc private func variantPicked() { select(picker.selectedSegment) }

	private func select(_ index: Int) {
		pills[variant].render(nil)
		variant = (index + pills.count) % pills.count
		picker.selectedSegment = variant
		setTheScreen()
		if frozen != .nothing { return freezeChanged() }
		update()
	}

	private func setTheScreen() {
		pretendScreen?.orderOut(nil)
		pretendScreen = nil
		Stage.pretend = nil
		let hasNotch = Stage.real.notch != nil
		let needed = arguments.contains("--pretend-screen") ? Self.needsNotch[variant] ?? false : Self.needsNotch[variant]
		guard let needed, needed != hasNotch || arguments.contains("--pretend-screen") else { return }
		let screen = PretendScreen(hasNotch: needed)
		pretendScreen = screen
		Stage.pretend = screen.stage
		screen.orderFrontRegardless()
		if !arguments.contains("--no-panel") { panel.orderFrontRegardless() }
	}

	@objc private func lookChanged() {
		CapsulePill.gapBelow = [24, 40, 64][gap.indexOfSelectedItem]
		Look.increaseContrast = contrast.state == .on
		Look.reduceMotion = motion.state == .on
		Look.appearance = [nil, .aqua, .darkAqua][theme.indexOfSelectedItem]
		if frozen != .nothing { return freezeChanged() }
		update()
	}

	// States held still

	private var frozen: Frozen { Frozen(rawValue: freeze.titleOfSelectedItem!)! }

	@objc private func freezeChanged() {
		demo?.invalidate()
		let pill = pills[variant]
		switch frozen {
		case .nothing: return update()
		case .copied: pill.render(.init(phase: .copied(reason: "There was no text field to put it in.")))
		case .failed: pill.render(.init(phase: .failed))
		case .microphoneOff: pill.render(.init(phase: .microphoneOff))
		case .transcribing: pill.render(.init(phase: .transcribing))
		case .limit: pill.render(.init(phase: .stoppedAtLimit))
		case .nothingHeard: pill.render(.init(phase: .nothingHeard))
		case .countdown, .overlap, .recording:
			pill.render(.init(earlier: frozen == .overlap ? 1 : 0, phase: .recording))
			var step = 0.0
			if frozen == .countdown { pill.setRemaining(60) }
			let isCounting = frozen == .countdown
			demo = .scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in
				step += 0.05
				let level = Float(abs(sin(step * 7) * sin(step * 1.7)) * 0.8 + 0.1)
				let remaining = 60 - Int(step) % 60
				MainActor.assumeIsolated {
					pill.setLevel(level)
					if isCounting { pill.setRemaining(remaining) }
				}
			}
		}
	}

	// Dictating

	private func start(_ key: HotKey) {
		guard recording == nil, frozen == .nothing else { return }
		clearMessage()
		guard isMicrophoneOff.state == .off else { return show(.microphoneOff) }
		let clip = argument("pretend")
		switch AVCaptureDevice.authorizationStatus(for: .audio) {
		case _ where clip != nil: break
		case .authorized: break
		case .notDetermined: return AVCaptureDevice.requestAccess(for: .audio) { _ in }
		default: return show(.microphoneOff)
		}
		let dictation = Dictation(live: .off)
		do {
			let onFrame: @Sendable @MainActor ([Float], [Float]) -> Void = { [weak self] frame, levels in
				guard let self, recording === dictation else { return }
				for (index, level) in levels.enumerated() {
					DispatchQueue.main.asyncAfter(deadline: .now() + Double(index) * 0.025) { [weak self] in
						guard let self, recording === dictation else { return }
						self.level = max(level, self.level * 0.75)
						pills[variant].setLevel(self.level)
					}
				}
				speech.feed(dictation, frame) { _ in }
			}
			if let clip { try microphone.pretend(clip, onFrame: onFrame) } else { try microphone.start(onFrame: onFrame) }
		} catch {
			status.stringValue = "Microphone: \(error.localizedDescription)"
			return show(.microphoneOff)
		}
		recording = dictation
		startedBy = key
		showsRecording = key == .toggle
		update()
		guard key == .hold else { return }
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
			guard let self, recording === dictation else { return }
			showsRecording = true
			update()
		}
	}

	private func stop() {
		guard let dictation = recording else { return }
		microphone.stop()
		recording = nil
		guard showsRecording else {
			speech.cancel(dictation)
			return update()
		}
		dictation.stoppedAt = .now
		pending.append(dictation)
		transcribe(dictation, as: Outcome(rawValue: outcome.indexOfSelectedItem)!)
		update()
	}

	private func transcribe(_ dictation: Dictation, as outcome: Outcome) {
		let wanted = [0, 1, 3, 10][delay.indexOfSelectedItem]
		speech.finish(dictation) { [weak self] result, took in
			DispatchQueue.main.asyncAfter(deadline: .now() + max(0, Double(wanted) - took)) {
				self?.resolve(dictation, result, as: outcome, took: took)
			}
		}
	}

	private func resolve(
		_ dictation: Dictation, _ result: Swift.Result<String, Error>, as outcome: Outcome, took: Double
	) {
		guard let index = pending.firstIndex(where: { $0 === dictation }) else { return }
		pending.remove(at: index)
		let text = (try? result.get()) ?? ""
		status.stringValue = "Transcribed in \(took.formatted(.number.precision(.fractionLength(2)))) s"
		switch outcome {
		case .failed:
			failed = dictation
			showOrWait(.failed)
		case _ where text.isEmpty:
			transcript.stringValue = ""
			showOrWait(.nothingHeard)
		case .inserted: transcript.stringValue = text
		case .copied:
			transcript.stringValue = text
			NSPasteboard.general.clearContents()
			NSPasteboard.general.setString(text, forType: .string)
			showOrWait(.copied(reason: "There was no text field to put it in."))
		}
		if message == nil { update() }
	}

	private var failed: Dictation?

	private func showOrWait(_ phase: Phase) {
		waiting.removeAll { $0 == phase }
		waiting.append(phase)
		waiting.sort { $0 == .failed && $1 != .failed }
		update()
	}

	private func show(_ phase: Phase) {
		message = phase
		update()
		let hasButton = phase.message?.button != nil
		var remaining = hasButton ? 8.0 : 2.0
		messageTimer?.invalidate()
		messageTimer = .scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
			MainActor.assumeIsolated {
				guard let self = self else { return }
				let isHovered = self.pills[self.variant].contains(NSEvent.mouseLocation)
				self.pills[self.variant].setReachable(hasButton && isHovered)
				if isHovered { return }
				remaining -= 0.1
				guard remaining <= 0 else { return }
				self.clearMessage()
				self.update()
			}
		}
		let spoken = phase.message!
		NSAccessibility.post(
			element: panel, notification: .announcementRequested,
			userInfo: [
				.announcement: "\(spoken.title). \(spoken.detail)",
				.priority: NSAccessibilityPriorityLevel.high.rawValue,
			])
	}

	private func clearMessage() {
		messageTimer?.invalidate()
		message = nil
	}

	private func pillButtonPressed() {
		guard frozen == .nothing else { return }
		let pressed = message
		clearMessage()
		if pressed == .microphoneOff {
			NSWorkspace.shared.open(
				URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone")!)
		} else if let dictation = failed {
			pending.append(dictation)
			transcribe(dictation, as: .inserted)
		}
		update()
	}

	private func escape() {
		if let dictation = recording {
			microphone.stop()
			recording = nil
			speech.cancel(dictation)
		} else {
			_ = pending.popLast()
		}
		update()
	}

	private func update() {
		guard frozen == .nothing else { return }
		let isBusy = recording != nil || !pending.isEmpty
		isBusy ? register(.escape) : unregister(.escape)
		if !isBusy, message == nil, !waiting.isEmpty { return show(waiting.removeFirst()) }
		let pill = pills[variant]
		if recording != nil, showsRecording {
			pill.render(.init(earlier: pending.count, phase: .recording))
		} else if let newest = pending.last {
			pill.render(.init(earlier: pending.count - 1, phase: .transcribing, stoppedAt: newest.stoppedAt))
		} else {
			pill.render(message.map { .init(phase: $0) })
		}
	}

	// Shortcuts

	private func installHotKeys() {
		var kinds = [kEventHotKeyPressed, kEventHotKeyReleased].map {
			EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
		}
		InstallEventHandler(
			GetApplicationEventTarget(),
			{ _, event, context in
				var id = EventHotKeyID()
				GetEventParameter(
					event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
					MemoryLayout<EventHotKeyID>.size, nil, &id)
				let lab = Unmanaged<Lab>.fromOpaque(context!).takeUnretainedValue()
				lab.handle(HotKey(rawValue: id.id)!, isPress: GetEventKind(event) == UInt32(kEventHotKeyPressed))
				return noErr
			}, kinds.count, &kinds, Unmanaged.passUnretained(self).toOpaque(), nil)
		for key in HotKey.allCases where key != .escape { register(key) }
	}

	private func handle(_ key: HotKey, isPress: Bool) {
		switch (key, isPress) {
		case (.hold, true): start(.hold)
		case (.hold, false): if startedBy == .hold { stop() }
		case (.toggle, true): recording == nil ? start(.toggle) : startedBy == .toggle ? stop() : ()
		case (.capsule, true): select(0)
		case (.notch, true): select(1)
		case (.tab, true): select(2)
		case (.topCapsule, true): select(3)
		case (.escape, true): escape()
		default: break
		}
	}

	private func register(_ key: HotKey) {
		guard hotKeys[key] == nil else { return }
		var reference: EventHotKeyRef?
		let modifiers = key == .escape ? 0 : UInt32(controlKey | optionKey)
		let result = RegisterEventHotKey(
			UInt32(key.keyCode), modifiers, EventHotKeyID(signature: 0x5049_4C4C, id: key.rawValue),
			GetApplicationEventTarget(), 0, &reference)
		guard result == noErr else {
			status.stringValue = "Shortcut \(key) refused: \(result)"
			return
		}
		hotKeys[key] = reference
	}

	private func unregister(_ key: HotKey) {
		guard let reference = hotKeys.removeValue(forKey: key) else { return }
		UnregisterEventHotKey(reference)
	}
}
