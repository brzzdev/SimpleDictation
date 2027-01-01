import AppKit

if let index = CommandLine.arguments.firstIndex(of: "--bench") {
	let model = Bundle.main.object(forInfoDictionaryKey: "ModelPath") as! String
	try bench(model: model, clip: CommandLine.arguments[index + 1])
	exit(0)
}

let lab = MainActor.assumeIsolated { Lab() }
NSApplication.shared.delegate = lab
NSApplication.shared.setActivationPolicy(.accessory)
NSApplication.shared.run()
