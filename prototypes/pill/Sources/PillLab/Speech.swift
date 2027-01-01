import AVFoundation
import TranscribeCpp

enum LiveText: Int, CaseIterable {
	case off
	case steady
	case fast
	case fastest

	var title: String {
		switch self {
		case .off: "Off"
		case .steady: "Steady (1.1 s behind)"
		case .fast: "Fast (0.6 s behind)"
		case .fastest: "Fastest (0.3 s behind)"
		}
	}

	var options: ParakeetBufferedStreamOptions? {
		switch self {
		case .off: nil
		case .steady: .init(leftMs: 5600, chunkMs: 560, rightMs: 560)
		case .fast: .init(leftMs: 5600, chunkMs: 160, rightMs: 400)
		case .fastest: .init(leftMs: 5600, chunkMs: 80, rightMs: 240)
		}
	}
}

final class Dictation {
	let live: LiveText
	var stoppedAt = Date.now
	fileprivate(set) var pcm: [Float] = []
	fileprivate var stream: TranscribeCpp.Stream?

	init(live: LiveText) { self.live = live }
}

final class Speech {
	private let queue = DispatchQueue(label: "speech", qos: .userInitiated)
	private var liveSession: Session?
	private var session: Session?

	func load(_ path: String, then completion: @escaping (String) -> Void) {
		queue.async { [self] in
			let status: String
			do {
				let model = try Model(path: path)
				session = try model.session()
				liveSession = try model.session()
				_ = try session!.run(Array(repeating: 0, count: 16000), options: .init(timestamps: .none))
				status = "Parakeet loaded (\(model.backend))"
			} catch {
				status = "No speech model: \(error)"
			}
			DispatchQueue.main.async { completion(status) }
		}
	}

	func feed(_ dictation: Dictation, _ frame: [Float], onText: @escaping (String) -> Void) {
		queue.async { [self] in
			dictation.pcm += frame
			guard let options = dictation.live.options, let liveSession else { return }
			do {
				let stream = try dictation.stream ?? liveSession.stream(.init(), .init(family: .parakeetBuffered(options)))
				dictation.stream = stream
				guard try stream.feed(frame).resultChanged else { return }
				let text = stream.text.display
				DispatchQueue.main.async { onText(text) }
			} catch {
				NSLog("live text failed: \(error)")
			}
		}
	}

	func finish(_ dictation: Dictation, then completion: @escaping (Swift.Result<String, Error>, Double) -> Void) {
		queue.async { [self] in
			let start = ContinuousClock.now
			_ = try? dictation.stream?.finalize()
			dictation.stream = nil
			let result = Swift.Result {
				try session.map { try $0.run(dictation.pcm, options: .init(timestamps: .none)).text } ?? ""
			}
			let took = (ContinuousClock.now - start) / .seconds(1)
			DispatchQueue.main.async { completion(result, took) }
		}
	}

	func cancel(_ dictation: Dictation) { queue.async { dictation.stream = nil } }
}

func readClip(_ path: String) throws -> [Float] {
	let file = try AVAudioFile(forReading: URL(filePath: path), commonFormat: .pcmFormatFloat32, interleaved: false)
	let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
	try file.read(into: buffer)
	return Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
}

private func levels(of frame: [Float]) -> [Float] {
	let size = max(1, frame.count / 4)
	return stride(from: 0, to: frame.count, by: size).prefix(4).map { start in
		let slice = frame[start..<min(start + size, frame.count)]
		let power = slice.reduce(0) { $0 + $1 * $1 } / Float(slice.count)
		return min(1, max(0, (10 * log10(max(power, 1e-9)) + 55) / 40))
	}
}

final class Microphone {
	private var engine: AVAudioEngine?
	private var clipTimer: Timer?

	/// Stands in for the microphone with `--pretend clip.wav`, a 16 kHz mono file.
	func pretend(_ path: String, onFrame: @escaping @Sendable @MainActor ([Float], [Float]) -> Void) throws {
		let pcm = try readClip(path)
		nonisolated(unsafe) var offset = 0
		clipTimer = .scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
			let end = min(offset + 1600, pcm.count)
			let frame = offset < end ? Array(pcm[offset..<end]) : Array(repeating: 0, count: 1600)
			offset = end
			MainActor.assumeIsolated { onFrame(frame, levels(of: frame)) }
		}
	}

	/// The tap delivers about 100 ms at a time, so each frame carries four levels to play back evenly.
	func start(onFrame: @escaping @Sendable @MainActor ([Float], [Float]) -> Void) throws {
		let engine = AVAudioEngine()
		let input = engine.inputNode
		let format = input.outputFormat(forBus: 0)
		let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!
		guard let made = AVAudioConverter(from: format, to: target) else { throw CocoaError(.featureUnsupported) }
		let converter = made
		try input.installAudioTap(
			onBus: 0, bufferSize: AVAudioFrameCount(format.sampleRate / 10), format: format
		) { readOnly, _ in
			nonisolated(unsafe) let buffer = AVAudioPCMBuffer(copying: readOnly)
			let capacity = AVAudioFrameCount(Double(buffer.frameLength) * 16000 / format.sampleRate) + 32
			let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: capacity)!
			nonisolated(unsafe) var isFed = false
			converter.convert(to: output, error: nil) { _, status in
				status.pointee = isFed ? .noDataNow : .haveData
				defer { isFed = true }
				return isFed ? nil : buffer
			}
			let frame = Array(UnsafeBufferPointer(start: output.floatChannelData![0], count: Int(output.frameLength)))
			guard !frame.isEmpty else { return }
			let loudness = levels(of: frame)
			DispatchQueue.main.async { onFrame(frame, loudness) }
		}
		try engine.start()
		self.engine = engine
	}

	func stop() {
		clipTimer?.invalidate()
		engine?.inputNode.removeTap(onBus: 0)
		engine?.stop()
		engine = nil
	}
}

/// `PillLab --bench clip.wav` times the live settings without showing anything.
func bench(model path: String, clip: String) throws {
	let pcm = try readClip(clip)
	let model = try Model(path: path)
	let session = try model.session()
	_ = try session.run(pcm, options: .init(timestamps: .none))
	let clock = ContinuousClock()
	for live in LiveText.allCases where live.options != nil {
		let stream = try session.stream(.init(), .init(family: .parakeetBuffered(live.options!)))
		var busy = 0.0
		var changes = 0
		var first: Double?
		let begin = clock.now
		for offset in stride(from: 0, to: pcm.count, by: 800) {
			let end = min(offset + 800, pcm.count)
			let due = begin + .seconds(Double(end) / 16000)
			while clock.now < due { usleep(1000) }
			let start = clock.now
			if try stream.feed(Array(pcm[offset..<end])).resultChanged { changes += 1 }
			busy += (clock.now - start) / .seconds(1)
			if first == nil, !stream.text.display.isEmpty { first = (clock.now - begin) / .seconds(1) }
		}
		let busyError = Swift.Result { try model.session().run(pcm, options: .init(timestamps: .none)).text }
		try stream.finalize()
		let text = stream.snapshot.text
		print("\(live): first words \(first ?? -1) s, busy \(Int(busy / (Double(pcm.count) / 16000) * 100))%, \(changes) changes")
		print("  \(text)")
		if case let .failure(error) = busyError { print("  full pass while live: \(error)") }
	}
	let start = clock.now
	let text = try session.run(pcm, options: .init(timestamps: .none)).text
	print("full pass: \((clock.now - start) / .seconds(1)) s\n  \(text)")
}
