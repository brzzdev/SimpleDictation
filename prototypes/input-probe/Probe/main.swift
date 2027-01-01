import AppKit
import ApplicationServices
import Carbon
import os

let logger = Logger(subsystem: "dev.brzz.DictationProbe", category: "probe")
let pastedText = "Probe pasted this. "

enum KeyCode {
	static let delete: Int64 = 51
	static let e: Int64 = 14
	static let escape: Int64 = 53
	static let fn: Int64 = 63
	static let globeAction: Int64 = 179
	static let leftArrow: Int64 = 123
	static let space: Int64 = 49
	static let upArrow: Int64 = 126
	static let v: Int64 = 9
}

enum HotKey: UInt32 {
	case focus = 1
	case optionSpace
	case paste
	case escape

	var name: String {
		switch self {
		case .escape: "Escape"
		case .focus: "⌃⌥F"
		case .optionSpace: "⌥Space"
		case .paste: "⌃⌥V"
		}
	}
}

final class Probe: NSObject, NSApplicationDelegate {
	let logView = NSTextView()
	let tapPicker = NSSegmentedControl(
		labels: ["Tap off", "Listen only", "Active"], trackingMode: .selectOne, target: nil, action: nil)
	let blockGlobe = NSButton(checkboxWithTitle: "Block key code 179", target: nil, action: nil)
	let armEscape = NSButton(checkboxWithTitle: "Register Escape", target: nil, action: nil)
	let statusLabel = NSTextField(wrappingLabelWithString: "")
	var panel: NSPanel!
	var tap: CFMachPort?
	var tapSource: CFRunLoopSource?
	var hotKeys: [HotKey: EventHotKeyRef] = [:]
	var lastStatus = ""
	var fnDownAt: TimeInterval?
	var windowsAtFnDown: Set<String> = []

	func applicationDidFinishLaunching(_: Notification) {
		buildPanel()
		installHotKeyHandler()
		for key in [HotKey.focus, .optionSpace, .paste] { register(key) }
		DistributedNotificationCenter.default().addObserver(
			self, selector: #selector(inputSourceChanged),
			name: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil)
		Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.refreshStatus() }
		let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
		note("--- launched build \(build), macOS \(ProcessInfo.processInfo.operatingSystemVersionString)")
		refreshStatus()
	}

	func note(_ text: String) {
		logger.notice("\(text, privacy: .public)")
		let time = Date.now.formatted(.dateTime.hour().minute().second().secondFraction(.fractional(3)))
		logView.textStorage?.append(NSAttributedString(
			string: "\(time)  \(text)\n",
			attributes: [
				.font: NSFont.monospacedSystemFont(ofSize: 11, weight: .regular),
				.foregroundColor: NSColor.labelColor,
			]))
		logView.scrollToEndOfDocument(nil)
	}

	func buildPanel() {
		panel = NSPanel(
			contentRect: NSRect(x: 40, y: 80, width: 760, height: 460),
			styleMask: [.titled, .resizable, .nonactivatingPanel, .utilityWindow],
			backing: .buffered, defer: false)
		panel.title = "DictationProbe"
		panel.level = .floating
		panel.hidesOnDeactivate = false
		panel.becomesKeyOnlyIfNeeded = true
		panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

		tapPicker.selectedSegment = 0
		tapPicker.target = self
		tapPicker.action = #selector(tapModeChanged)
		blockGlobe.target = self
		blockGlobe.action = #selector(blockGlobeChanged)
		armEscape.target = self
		armEscape.action = #selector(armEscapeChanged)

		func button(_ title: String, _ action: Selector) -> NSButton {
			NSButton(title: title, target: self, action: action)
		}
		func row(_ views: [NSView]) -> NSStackView {
			let stack = NSStackView(views: views)
			stack.spacing = 8
			return stack
		}
		let scroll = NSScrollView()
		scroll.hasVerticalScroller = true
		scroll.documentView = logView
		logView.isEditable = false
		logView.autoresizingMask = [.width]
		logView.minSize = .zero
		logView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
		logView.isVerticallyResizable = true
		statusLabel.font = .monospacedSystemFont(ofSize: 11, weight: .regular)

		let stack = NSStackView(views: [
			row([tapPicker, blockGlobe, armEscape]),
			row([
				button("Ask: Input Monitoring", #selector(askListen)),
				button("Ask: Override (all apps)", #selector(askOverride)),
				button("Pane A", #selector(openPaneA)),
				button("Pane B", #selector(openPaneB)),
				button("Mark", #selector(mark)),
				button("Relaunch", #selector(relaunch)),
				button("Quit", #selector(quit)),
			]),
			statusLabel,
			scroll,
		])
		stack.orientation = .vertical
		stack.alignment = .leading
		stack.edgeInsets = NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12)
		panel.contentView = stack
		scroll.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -24).isActive = true
		scroll.setContentHuggingPriority(.defaultLow, for: .vertical)
		panel.orderFrontRegardless()
	}

	var markCount = 0

	@objc func mark() {
		markCount += 1
		note("=== mark \(markCount)")
	}

	@objc func quit() { NSApp.terminate(nil) }

	@objc func relaunch() {
		let configuration = NSWorkspace.OpenConfiguration()
		configuration.createsNewApplicationInstance = true
		configuration.activates = false
		NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { _, error in
			DispatchQueue.main.async {
				if let error { self.note("relaunch failed: \(error.localizedDescription)") } else { NSApp.terminate(nil) }
			}
		}
	}

	// Permissions

	@objc func askListen() { note("CGRequestListenEventAccess returned \(CGRequestListenEventAccess())") }

	@objc func askOverride() {
		note("override request with prompt returned \(trusted(for: kAXTrustedCheckTargetAllApplications, prompt: true))")
	}

	@objc func openPaneA() { openPane("Privacy_Accessibility") }

	@objc func openPaneB() { openPane("Privacy_AccessibilityApps") }

	func openPane(_ anchor: String) {
		let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(anchor)")!
		note("open \(anchor): \(NSWorkspace.shared.open(url))")
	}

	func trusted(for target: CFString, prompt: Bool) -> Bool {
		AXIsProcessTrustedWithOptions([
			kAXTrustedCheckOptionPrompt.takeUnretainedValue(): prompt,
			kAXTrustedCheckOptionTargetBundleIdentifier: target,
		] as CFDictionary)
	}

	func refreshStatus() {
		let usage = CFPreferencesCopyAppValue("AppleFnUsageType" as CFString, "com.apple.HIToolbox" as CFString)
		let tapState = tap.map { CGEvent.tapIsEnabled(tap: $0) ? "enabled" : "DISABLED" } ?? "none"
		let status = [
			"AXIsProcessTrusted=\(AXIsProcessTrusted())",
			"allApps=\(trusted(for: kAXTrustedCheckTargetAllApplications, prompt: false))",
			"listen=\(CGPreflightListenEventAccess())",
			"post=\(CGPreflightPostEventAccess())",
			"fnUsage=\(usage.map { "\($0)" } ?? "unreadable")",
			"tap=\(tapState)",
		].joined(separator: "  ")
		statusLabel.stringValue = status
		guard status != lastStatus else { return }
		lastStatus = status
		note("status: \(status)")
	}

	// Event tap

	@objc func blockGlobeChanged() { note("block 179 = \(blockGlobe.state == .on)") }

	@objc func tapModeChanged() {
		if let tap, let tapSource {
			CGEvent.tapEnable(tap: tap, enable: false)
			CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes)
			CFMachPortInvalidate(tap)
		}
		tap = nil
		tapSource = nil
		let mode = tapPicker.selectedSegment
		guard mode > 0 else {
			note("tap off")
			return
		}
		let types: [CGEventType] = [.flagsChanged, .keyDown, .keyUp]
		let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
		let created = CGEvent.tapCreate(
			tap: .cgSessionEventTap, place: .headInsertEventTap,
			options: mode == 1 ? .listenOnly : .defaultTap,
			eventsOfInterest: mask,
			callback: { _, type, event, info in
				Unmanaged<Probe>.fromOpaque(info!).takeUnretainedValue().handle(type, event)
			},
			userInfo: Unmanaged.passUnretained(self).toOpaque())
		note("tap \(mode == 1 ? "listen only" : "active"): \(created == nil ? "FAILED to create" : "created")")
		guard let created else { return }
		tap = created
		tapSource = CFMachPortCreateRunLoopSource(nil, created, 0)
		CFRunLoopAddSource(CFRunLoopGetMain(), tapSource, .commonModes)
	}

	func handle(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
		let pass = Unmanaged.passUnretained(event)
		if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
			note("tap disabled by macOS (\(type == .tapDisabledByTimeout ? "timeout" : "user input")); re-enabling")
			if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
			return pass
		}
		let code = event.getIntegerValueField(.keyboardEventKeycode)
		let fnFlag = event.flags.contains(.maskSecondaryFn)
		if type == .flagsChanged {
			if code == KeyCode.fn { fnChanged(isDown: fnFlag) }
			return pass
		}
		let action = type == .keyDown ? "down" : "up"
		if code == KeyCode.globeAction {
			let blocks = blockGlobe.state == .on && tapPicker.selectedSegment == 2
			note("tap: 179 \(action)\(blocks ? " — BLOCKED" : "")")
			return blocks ? nil : pass
		}
		if let name = name(of: code, event.flags) {
			note("tap: \(name) \(action), fn flag \(fnFlag)")
		} else if fnDownAt != nil {
			note("tap: other key \(action) while fn held")
		}
		return pass
	}

	func name(of code: Int64, _ flags: CGEventFlags) -> String? {
		switch code {
		case KeyCode.delete where flags.contains(.maskSecondaryFn): "delete"
		case KeyCode.e where flags.contains(.maskSecondaryFn): "E"
		case KeyCode.escape: "escape"
		case KeyCode.leftArrow ... KeyCode.upArrow: "arrow \(code)"
		case KeyCode.space where flags.contains(.maskAlternate): "⌥Space"
		case 115 ... 121 where flags.contains(.maskSecondaryFn): "navigation or forward delete \(code)"
		default: nil
		}
	}

	func fnChanged(isDown: Bool) {
		let now = ProcessInfo.processInfo.systemUptime
		if isDown {
			fnDownAt = now
			windowsAtFnDown = onScreenWindows()
			note("tap: fn DOWN, secure input \(IsSecureEventInputEnabled())")
			return
		}
		let held = fnDownAt.map { String(format: "%.0f ms", (now - $0) * 1000) } ?? "unknown"
		fnDownAt = nil
		note("tap: fn UP after \(held)")
		let before = windowsAtFnDown
		DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
			let new = self.onScreenWindows().subtracting(before)
			self.note("1 s after fn: new windows \(new.isEmpty ? "none" : new.sorted().joined(separator: ", "))")
		}
	}

	func onScreenWindows() -> Set<String> {
		let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []
		return Set(list.map { "\($0[kCGWindowOwnerName as String] ?? "?")#\($0[kCGWindowNumber as String] ?? "?")" })
	}

	@objc func inputSourceChanged() { note("macOS changed the input source") }

	// Carbon shortcuts

	func installHotKeyHandler() {
		let kinds = [kEventHotKeyPressed, kEventHotKeyReleased]
		let types = kinds.map { EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0)) }
		InstallEventHandler(GetEventDispatcherTarget(), { _, event, info in
			var id = EventHotKeyID()
			GetEventParameter(
				event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
				MemoryLayout<EventHotKeyID>.size, nil, &id)
			let isDown = GetEventKind(event) == UInt32(kEventHotKeyPressed)
			Unmanaged<Probe>.fromOpaque(info!).takeUnretainedValue().hotKey(HotKey(rawValue: id.id)!, isDown: isDown)
			return noErr
		}, types.count, types, Unmanaged.passUnretained(self).toOpaque(), nil)
	}

	func register(_ key: HotKey) {
		let (code, modifiers): (Int, Int) = switch key {
		case .escape: (kVK_Escape, 0)
		case .focus: (kVK_ANSI_F, controlKey | optionKey)
		case .optionSpace: (kVK_Space, optionKey)
		case .paste: (kVK_ANSI_V, controlKey | optionKey)
		}
		var ref: EventHotKeyRef?
		let status = RegisterEventHotKey(
			UInt32(code), UInt32(modifiers), EventHotKeyID(signature: 0x5052_4F42, id: key.rawValue),
			GetEventDispatcherTarget(), 0, &ref)
		hotKeys[key] = ref
		note("register \(key.name): \(status == noErr ? "ok" : "error \(status)")")
	}

	@objc func armEscapeChanged() {
		if armEscape.state == .on {
			register(.escape)
			return
		}
		if let ref = hotKeys.removeValue(forKey: .escape) { UnregisterEventHotKey(ref) }
		note("unregister Escape")
	}

	func hotKey(_ key: HotKey, isDown: Bool) {
		let front = NSWorkspace.shared.frontmostApplication?.localizedName ?? "nothing"
		note("shortcut: \(key.name) \(isDown ? "DOWN" : "UP") in \(front), secure input \(IsSecureEventInputEnabled())")
		guard !isDown else { return }
		switch key {
		case .escape, .optionSpace: return
		case .focus: describeFocus()
		case .paste: paste()
		}
	}

	// Focus and pasting

	func focusedElement(of app: AXUIElement) -> (AXUIElement?, AXError) {
		AXUIElementSetMessagingTimeout(app, 0.5)
		var value: CFTypeRef?
		let error = AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &value)
		return (value.map { $0 as! AXUIElement }, error)
	}

	func attribute(_ name: String, of element: AXUIElement) -> Any? {
		var value: CFTypeRef?
		AXUIElementCopyAttributeValue(element, name as CFString, &value)
		return value
	}

	@discardableResult
	func describeFocus() -> AXUIElement? {
		guard let app = NSWorkspace.shared.frontmostApplication else { return nil }
		let start = ProcessInfo.processInfo.systemUptime
		let (element, error) = focusedElement(of: AXUIElementCreateApplication(app.processIdentifier))
		let took = String(format: "%.0f ms", (ProcessInfo.processInfo.systemUptime - start) * 1000)
		let (systemElement, systemError) = focusedElement(of: AXUIElementCreateSystemWide())
		let systemRole = systemElement.flatMap { attribute(kAXRoleAttribute, of: $0) } ?? "none"
		guard let element else {
			note("focus in \(app.localizedName ?? "?"): NONE, error \(error.rawValue), \(took); system-wide \(systemRole), error \(systemError.rawValue)")
			return nil
		}
		var settable = DarwinBoolean(false)
		AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &settable)
		let role = attribute(kAXRoleAttribute, of: element) ?? "none"
		let subrole = attribute(kAXSubroleAttribute, of: element) ?? "none"
		let hasRange = attribute(kAXSelectedTextRangeAttribute, of: element) != nil
		note("focus in \(app.localizedName ?? "?"): role \(role), subrole \(subrole), value settable \(settable), text range \(hasRange), \(took); system-wide \(systemRole), error \(systemError.rawValue)")
		return element
	}

	func paste() {
		guard NSEvent.modifierFlags.isDisjoint(with: [.command, .control, .option, .shift]) else {
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { self.paste() }
			return
		}
		let element = describeFocus()
		let before = element.flatMap { attribute(kAXNumberOfCharactersAttribute, of: $0) as? Int }
		NSPasteboard.general.clearContents()
		NSPasteboard.general.setString(pastedText, forType: .string)
		for isDown in [true, false] {
			let event = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(KeyCode.v), keyDown: isDown)
			event?.flags = .maskCommand
			event?.post(tap: .cgSessionEventTap)
		}
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
			let after = element.flatMap { self.attribute(kAXNumberOfCharactersAttribute, of: $0) as? Int }
			let count = { (value: Int?) in value.map { "\($0)" } ?? "unknown" }
			self.note("sent ⌘V, post access \(CGPreflightPostEventAccess()); characters \(count(before)) → \(count(after))")
		}
	}
}

let delegate = Probe()
NSApplication.shared.delegate = delegate
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.run()
