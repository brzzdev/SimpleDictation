import AppKit
import os

let logger = Logger(subsystem: "dev.brzz.DictationProbeTarget", category: "target")

final class Target: NSObject, NSApplicationDelegate, NSTextFieldDelegate {
	let plain = NSTextField(string: "")
	let secure = NSSecureTextField(string: "")
	var window: NSWindow!

	func applicationDidFinishLaunching(_: Notification) {
		let menu = NSMenu()
		let edit = NSMenuItem()
		edit.submenu = NSMenu(title: "Edit")
		edit.submenu?.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
		let app = NSMenuItem()
		app.submenu = NSMenu()
		app.submenu?.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
		menu.items = [app, edit]
		NSApp.mainMenu = menu

		plain.placeholderString = "Plain field"
		secure.placeholderString = "Password field"
		for field in [plain, secure] { field.delegate = self }
		let stack = NSStackView(views: [plain, secure])
		stack.orientation = .vertical
		stack.edgeInsets = NSEdgeInsets(top: 20, left: 20, bottom: 20, right: 20)
		window = NSWindow(
			contentRect: NSRect(x: 700, y: 400, width: 420, height: 120),
			styleMask: [.titled, .closable], backing: .buffered, defer: false)
		window.title = "ProbeTarget"
		window.contentView = stack
		window.makeKeyAndOrderFront(nil)
		NSApp.activate()

		NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown, .keyUp]) { event in
			self.record(event)
			return event
		}
	}

	var focused: String {
		guard let editor = window.firstResponder as? NSTextView else { return "no field" }
		return editor.delegate === secure ? "password field" : "plain field"
	}

	func record(_ event: NSEvent) {
		let names: [UInt16: String] = [9: "V", 49: "space", 53: "escape", 63: "fn", 179: "179"]
		let name = names[event.keyCode] ?? "other key"
		let kind = switch event.type {
		case .flagsChanged: "flags"
		case .keyDown: "down"
		default: "up"
		}
		let option = event.modifierFlags.contains(.option)
		let command = event.modifierFlags.contains(.command)
		logger.notice("RECEIVED \(name, privacy: .public) \(kind, privacy: .public), option \(option), command \(command), in \(self.focused, privacy: .public)")
	}

	func controlTextDidChange(_ notification: Notification) {
		let field = notification.object as! NSTextField
		logger.notice("\(field === self.secure ? "password" : "plain", privacy: .public) field now has \(field.stringValue.count) characters")
	}
}

let delegate = Target()
NSApplication.shared.delegate = delegate
NSApplication.shared.setActivationPolicy(.regular)
NSApplication.shared.run()
