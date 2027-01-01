import AVFoundation
import Foundation
import Speech
import TranscribeCpp

struct Row: Codable {
  var config: String
  var clip: String
  var audioSeconds: Double
  var loadSeconds: Double?
  var coldSeconds: Double?
  var warmSeconds: [Double] = []
  var finalPassSeconds: [Double]?
  var firstTextSeconds: Double?
  var footprintMB: Double
  var peakFootprintMB: Double
  var residentMB: Double
  var backend: String?
  var distinctTranscripts: Int
  var transcript: String
  var finalPassTranscript: String?
}

struct Failure: Error, CustomStringConvertible { var description: String }

func memory() -> (footprint: Double, peak: Double, resident: Double) {
  var info = task_vm_info_data_t()
  var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
  let status = withUnsafeMutablePointer(to: &info) {
    $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
      task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
    }
  }
  precondition(status == KERN_SUCCESS)
  return (
    Double(info.phys_footprint) / 1e6, Double(info.ledger_phys_footprint_peak) / 1e6,
    Double(info.resident_size) / 1e6
  )
}

func seconds(_ duration: Duration) -> Double { duration / .seconds(1) }

func resource(_ name: String, _ ext: String) throws -> URL {
  guard let url = Bundle.main.url(forResource: name, withExtension: ext) else {
    throw Failure(description: "missing \(name).\(ext)")
  }
  return url
}

func samples(_ clip: String) throws -> [Float] {
  let file = try AVAudioFile(
    forReading: resource(clip, "wav"), commonFormat: .pcmFormatFloat32, interleaved: false)
  let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!
  try file.read(into: buffer)
  return Array(UnsafeBufferPointer(start: buffer.floatChannelData![0], count: Int(buffer.frameLength)))
}

func emit(_ row: Row) throws {
  let encoder = JSONEncoder()
  encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
  print(String(decoding: try encoder.encode(row), as: UTF8.self))
}

let arguments = Array(CommandLine.arguments.dropFirst())
func option(_ name: String) -> String? {
  guard let index = arguments.firstIndex(of: "--" + name) else { return nil }
  return arguments[index + 1]
}
func flag(_ name: String) -> Bool { arguments.contains("--" + name) }

let clock = ContinuousClock()
let vocabulary = ["/tackle", "DeepL", "foregroundColor", "Handy", "Tuist"]
let clips = (option("clips") ?? "full").split(separator: ",").map(String.init)
let config = option("config") ?? "unnamed"
let repeats = Int(option("repeats") ?? "5")!

func modelPath() throws -> String {
  let name = option("model")!
  if flag("downloaded") {
    return URL.applicationSupportDirectory.appending(path: "\(name).gguf").path
  }
  let bundled = try resource(name, "gguf")
  guard flag("fresh-copy") else { return bundled.path }
  let copy = URL.temporaryDirectory.appending(path: "\(UUID().uuidString).gguf")
  try FileManager.default.copyItem(at: bundled, to: copy)
  return copy.path
}

func benchBatch() throws {
  let path = try modelPath()
  var options = RunOptions(timestamps: .none, language: option("model") == "parakeet" ? nil : "en")
  if let style = option("style") { options.transcriptStyle = style == "clean" ? .clean : .verbatim }
  if flag("vocabulary") { options.vocabulary = vocabulary }
  options.prompt = option("prompt")
  let start = clock.now
  let model = try Model(path: path)
  let session = try model.session()
  let load = seconds(clock.now - start)
  if flag("fresh-copy") { try FileManager.default.removeItem(atPath: path) }
  for (index, clip) in clips.enumerated() {
    let pcm = try samples(clip)
    var texts: [String] = []
    var times: [Double] = []
    for _ in 0...repeats {
      let begin = clock.now
      texts.append(try session.run(pcm, options: options).text)
      times.append(seconds(clock.now - begin))
    }
    let used = memory()
    try emit(Row(
      config: config, clip: clip, audioSeconds: Double(pcm.count) / 16000,
      loadSeconds: index == 0 ? load : nil, coldSeconds: index == 0 ? times[0] : nil,
      warmSeconds: Array(times.dropFirst()), footprintMB: used.footprint, peakFootprintMB: used.peak,
      residentMB: used.resident, backend: model.backend, distinctTranscripts: Set(texts).count,
      transcript: texts.last!))
  }
}

func benchParakeetLive() async throws {
  let model = try Model(path: modelPath())
  let session = try model.session()
  for clip in clips {
    let pcm = try samples(clip)
    var delays: [Double] = []
    var texts: [String] = []
    var firstText: Double?
    var finalPasses: [Double] = []
    var finalText = ""
    for _ in 0..<repeats {
      let stream = try session.stream(
        .init(), .init(family: .parakeetBuffered(.init(leftMs: 5600, chunkMs: 560, rightMs: 560))))
      let begin = clock.now
      var offset = 0
      while offset < pcm.count {
        let end = min(offset + 1600, pcm.count)
        try await clock.sleep(until: begin + .seconds(Double(end) / 16000))
        _ = try stream.feed(Array(pcm[offset..<end]))
        if firstText == nil, !stream.text.display.isEmpty { firstText = seconds(clock.now - begin) }
        offset = end
      }
      let stop = clock.now
      try stream.finalize()
      texts.append(stream.snapshot.text)
      delays.append(seconds(clock.now - stop))
      let second = clock.now
      let options = RunOptions(timestamps: .none, vocabulary: vocabulary)
      finalText = try benchRun(session, pcm, options)
      finalPasses.append(seconds(clock.now - second))
    }
    let used = memory()
    try emit(Row(
      config: config, clip: clip, audioSeconds: Double(pcm.count) / 16000, warmSeconds: delays,
      finalPassSeconds: finalPasses, firstTextSeconds: firstText, footprintMB: used.footprint,
      peakFootprintMB: used.peak, residentMB: used.resident, backend: model.backend,
      distinctTranscripts: Set(texts).count, transcript: texts.last!, finalPassTranscript: finalText))
  }
}

func benchRun(_ session: Session, _ pcm: [Float], _ options: RunOptions) throws -> String {
  try session.run(pcm, options: options).text
}

final class Collector: @unchecked Sendable {
  let lock = NSLock()
  var final = ""
  var first: ContinuousClock.Instant?
  func add(_ text: String, isFinal: Bool) {
    lock.withLock {
      if first == nil, !text.isEmpty { first = ContinuousClock().now }
      if isFinal { final += text }
    }
  }
}

func benchApple() async throws {
  let locale = Locale(identifier: "en_GB")
  let dictation = option("apple") == "dictation"
  let live = flag("live")
  for clip in clips {
    let url = try resource(clip, "wav")
    let pcm = try samples(clip)
    var times: [Double] = []
    var texts: [String] = []
    var load: Double?
    var firstText: Double?
    for _ in 0...(live ? repeats - 1 : repeats) {
      let collector = Collector()
      let module: any SpeechModule
      let reader: Task<Void, Error>
      if dictation {
        let transcriber = DictationTranscriber(
          locale: locale, preset: live ? .progressiveLongDictation : .longDictation)
        module = transcriber
        reader = Task {
          for try await result in transcriber.results {
            collector.add(String(result.text.characters), isFinal: result.isFinal)
          }
        }
      } else {
        let transcriber = SpeechTranscriber(
          locale: locale, preset: live ? .progressiveTranscription : .transcription)
        module = transcriber
        reader = Task {
          for try await result in transcriber.results {
            collector.add(String(result.text.characters), isFinal: result.isFinal)
          }
        }
      }
      if let request = try await AssetInventory.assetInstallationRequest(supporting: [module]) {
        try await request.downloadAndInstall()
      }
      let analyzer = SpeechAnalyzer(
        modules: [module], options: .init(priority: .userInitiated, modelRetention: .processLifetime))
      if flag("vocabulary") {
        let context = AnalysisContext()
        context.contextualStrings[.general] = vocabulary
        try await analyzer.setContext(context)
      }
      let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [module])!
      guard format.sampleRate == 16000, format.commonFormat == .pcmFormatInt16 else {
        throw Failure(description: "unexpected format \(format)")
      }
      let loadStart = clock.now
      try await analyzer.prepareToAnalyze(in: format)
      if load == nil { load = seconds(clock.now - loadStart) }
      if live {
        let (input, feed) = AsyncStream<AnalyzerInput>.makeStream()
        try await analyzer.start(inputSequence: input)
        let begin = clock.now
        var offset = 0
        while offset < pcm.count {
          let end = min(offset + 1600, pcm.count)
          try await clock.sleep(until: begin + .seconds(Double(end) / 16000))
          let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(end - offset))!
          buffer.frameLength = buffer.frameCapacity
          for i in 0..<(end - offset) {
            buffer.int16ChannelData![0][i] = Int16(max(-1, min(1, pcm[offset + i])) * 32767)
          }
          feed.yield(AnalyzerInput(buffer: buffer))
          offset = end
        }
        let stop = clock.now
        feed.finish()
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        try await reader.value
        times.append(seconds(clock.now - stop))
        if firstText == nil, let first = collector.first { firstText = seconds(first - begin) }
      } else {
        let begin = clock.now
        try await analyzer.start(inputAudioFile: AVAudioFile(forReading: url), finishAfterFile: true)
        try await reader.value
        times.append(seconds(clock.now - begin))
      }
      texts.append(collector.final)
    }
    let used = memory()
    try emit(Row(
      config: config, clip: clip, audioSeconds: Double(pcm.count) / 16000, loadSeconds: load,
      coldSeconds: live ? nil : times[0], warmSeconds: live ? times : Array(times.dropFirst()),
      firstTextSeconds: firstText, footprintMB: used.footprint, peakFootprintMB: used.peak,
      residentMB: used.resident, distinctTranscripts: Set(texts).count, transcript: texts.last!))
  }
}

func proveSandbox() {
  let environment = ProcessInfo.processInfo.environment
  print("container id:", environment["APP_SANDBOX_CONTAINER_ID"] ?? "none")
  print("home is a container:", NSHomeDirectory().contains("/Library/Containers/"))
  let realHome = String(cString: getpwuid(getuid()).pointee.pw_dir)
  let descriptor = open(realHome + "/.zshrc", O_RDONLY)
  print("file outside the container:", descriptor < 0 ? String(cString: strerror(errno)) : "READABLE")
  if descriptor >= 0 { close(descriptor) }
}

func download() async throws {
  let (file, response) = try await URLSession.shared.download(from: URL(string: option("url")!)!)
  guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure(description: "HTTP error") }
  let folder = URL.applicationSupportDirectory
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  let target = folder.appending(path: "\(option("model")!).gguf")
  try? FileManager.default.removeItem(at: target)
  try FileManager.default.moveItem(at: file, to: target)
  print("downloaded bytes:", try FileManager.default.attributesOfItem(atPath: target.path)[.size]!)
}

Transcribe.setLogHandler { level, message in
  FileHandle.standardError.write(Data("[\(level)] \(message)\n".utf8))
}
setvbuf(stdout, nil, _IOLBF, 0)
do {
  switch arguments.first {
  case "sandbox": proveSandbox()
  case "download": try await download()
  case "batch": try benchBatch()
  case "parakeet-live": try await benchParakeetLive()
  case "apple": try await benchApple()
  default: throw Failure(description: "unknown mode")
  }
} catch {
  FileHandle.standardError.write(Data("error: \(error)\n".utf8))
  exit(1)
}
