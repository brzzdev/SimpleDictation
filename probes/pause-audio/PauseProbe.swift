import AppKit
import AVFoundation
import Carbon.HIToolbox
import CoreAudio


// ---- time and logging

func now() -> UInt64 { mach_absolute_time() }
let timebase: Double = {
  var info = mach_timebase_info_data_t()
  mach_timebase_info(&info)
  return Double(info.numer) / Double(info.denom) / 1_000_000
}()
var zero: UInt64 = now()
func ms(_ host: UInt64) -> Double { (Double(host) - Double(zero)) * timebase }

let logLock = NSLock()
func log(_ event: String, at host: UInt64 = now(), _ fields: [String: Any] = [:]) {
  var row = fields
  row["event"] = event
  row["ms"] = (ms(host) * 100).rounded() / 100
  let data = try! JSONSerialization.data(withJSONObject: row, options: [.sortedKeys])
  logLock.lock()
  FileHandle.standardOutput.write(data + Data("\n".utf8))
  logLock.unlock()
}

// ---- Core Audio properties

func address(
  _ selector: AudioObjectPropertySelector,
  _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
) -> AudioObjectPropertyAddress {
  .init(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
}

func value<T>(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector, _ initial: T) -> T? {
  var address = address(selector)
  var size = UInt32(MemoryLayout<T>.size)
  var result = initial
  let status = withUnsafeMutablePointer(to: &result) {
    AudioObjectGetPropertyData(id, &address, 0, nil, &size, $0)
  }
  return status == noErr ? result : nil
}

func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
  var address = address(selector)
  var size = UInt32(MemoryLayout<CFString?>.size)
  var result: Unmanaged<CFString>?
  let status = AudioObjectGetPropertyData(id, &address, 0, nil, &size, &result)
  return status == noErr ? result?.takeRetainedValue() as String? : nil
}

func objects(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> [AudioObjectID] {
  var address = address(selector)
  var size: UInt32 = 0
  guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
  var result = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
  guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &result) == noErr else { return [] }
  return result
}

let system = AudioObjectID(kAudioObjectSystemObject)

// ---- processes

typealias Responsible = @convention(c) (pid_t) -> pid_t
let responsible: Responsible? = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid")
  .map { unsafeBitCast($0, to: Responsible.self) }

struct Process {
  let id: AudioObjectID
  let pid: pid_t
  let bundleID: String
  let input: Bool
  let output: Bool
  var ownerPID: pid_t { responsible?(pid) ?? -1 }
  var owner: String? { NSRunningApplication(processIdentifier: ownerPID)?.bundleIdentifier }
  var fields: [String: Any] {
    [
      "bundleID": bundleID, "input": input, "name": NSRunningApplication(processIdentifier: pid)?.localizedName ?? "-",
      "object": id, "output": output, "owner": owner ?? "-", "ownerPID": ownerPID, "pid": pid,
    ]
  }
}

func processes() -> [Process] {
  objects(system, kAudioHardwarePropertyProcessObjectList).map {
    Process(
      id: $0,
      pid: value($0, kAudioProcessPropertyPID, pid_t(-1)) ?? -1,
      bundleID: string($0, kAudioProcessPropertyBundleID) ?? "?",
      input: value($0, kAudioProcessPropertyIsRunningInput, UInt32(0)) == 1,
      output: value($0, kAudioProcessPropertyIsRunningOutput, UInt32(0)) == 1
    )
  }
}

// ---- level recorder

/// Peaks in short chunks, stamped with the host time of the audio itself.
final class Levels {
  let name: String
  private let capacity = 200_000
  private let times: UnsafeMutablePointer<UInt64>
  private let peaks: UnsafeMutablePointer<Float>
  private(set) var count = 0
  private(set) var firstCallback: UInt64 = 0
  private(set) var firstSound: UInt64 = 0

  init(_ name: String) {
    self.name = name
    times = .allocate(capacity: capacity)
    peaks = .allocate(capacity: capacity)
  }

  func add(_ list: UnsafePointer<AudioBufferList>, _ time: UnsafePointer<AudioTimeStamp>, rate: Double) {
    if firstCallback == 0 { firstCallback = now() }
    let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
    let chunk = 128
    for buffer in buffers {
      guard let data = buffer.mData?.assumingMemoryBound(to: Float.self) else { continue }
      let channels = max(1, Int(buffer.mNumberChannels))
      let frames = Int(buffer.mDataByteSize) / 4 / channels
      var start = 0
      while start < frames {
        let end = min(frames, start + chunk)
        var peak: Float = 0
        for index in (start * channels)..<(end * channels) { peak = max(peak, abs(data[index])) }
        if count < capacity {
          times[count] = time.pointee.mHostTime + UInt64(Double(start) / rate * 1000 / timebase)
          peaks[count] = peak
          count += 1
        }
        if peak > 0.000_001, firstSound == 0 { firstSound = now() }
        start = end
      }
      break
    }
  }

  func dump() {
    let samples = (0..<count).map { index -> [Double] in
      let db = peaks[index] > 0 ? 20 * log10(Double(peaks[index])) : -200
      return [(ms(times[index]) * 10).rounded() / 10, (db * 10).rounded() / 10]
    }
    log("levels", ["name": name, "samples": samples])
  }
}

// ---- taps

func check(_ status: OSStatus, _ what: String) -> Bool {
  if status != noErr { log("error", ["status": status, "what": what]) }
  return status == noErr
}

final class Tap {
  let levels: Levels
  private var tap: AudioObjectID = 0
  private var aggregate: AudioObjectID = 0
  private var proc: AudioDeviceIOProcID?

  init?(_ name: String, objects: [AudioObjectID], mute: Bool) {
    levels = Levels(name)
    let description = CATapDescription(stereoMixdownOfProcesses: objects)
    description.name = "PauseProbe \(name)"
    description.isPrivate = true
    description.muteBehavior = mute ? .mutedWhenTapped : .unmuted
    let began = now()
    guard check(AudioHardwareCreateProcessTap(description, &tap), "create tap") else { return nil }
    let created = now()
    let settings: [String: Any] = [
      kAudioAggregateDeviceIsPrivateKey: true,
      kAudioAggregateDeviceNameKey: "PauseProbe \(name)",
      kAudioAggregateDeviceTapAutoStartKey: CommandLine.arguments.contains("--autostart"),
      kAudioAggregateDeviceTapListKey: [
        [kAudioSubTapDriftCompensationKey: true, kAudioSubTapUIDKey: description.uuid.uuidString]
      ],
      kAudioAggregateDeviceUIDKey: UUID().uuidString,
    ]
    guard check(AudioHardwareCreateAggregateDevice(settings as CFDictionary, &aggregate), "create aggregate") else { return nil }
    let aggregated = now()
    let rate = value(tap, kAudioTapPropertyFormat, AudioStreamBasicDescription())?.mSampleRate ?? 48_000
    let levels = levels
    guard
      check(
        AudioDeviceCreateIOProcIDWithBlock(&proc, aggregate, nil) { _, input, time, _, _ in
          levels.add(input, time, rate: rate)
        }, "create io proc"),
      check(AudioDeviceStart(aggregate, proc), "start tap")
    else { return nil }
    let started = now()
    log("tap started", at: began, [
      "aggregateMs": Double(aggregated - created) * timebase, "createMs": Double(created - began) * timebase,
      "mute": mute, "name": name, "rate": rate, "startMs": Double(started - aggregated) * timebase,
    ])
  }

  func stop() {
    let began = now()
    AudioDeviceStop(aggregate, proc)
    if let proc { AudioDeviceDestroyIOProcID(aggregate, proc) }
    AudioHardwareDestroyAggregateDevice(aggregate)
    AudioHardwareDestroyProcessTap(tap)
    log("tap stopped", at: began, ["name": levels.name, "tookMs": Double(now() - began) * timebase])
  }
}

// ---- microphone

func device(uid wanted: String) -> AudioObjectID? {
  objects(system, kAudioHardwarePropertyDevices).first {
    string($0, kAudioDevicePropertyDeviceUID)?.localizedCaseInsensitiveContains(wanted) == true
      || string($0, kAudioObjectPropertyName)?.localizedCaseInsensitiveContains(wanted) == true
  }
}

final class Microphone {
  let levels: Levels
  let device: AudioObjectID
  private var proc: AudioDeviceIOProcID?

  init?(device: AudioObjectID, name: String) {
    self.device = device
    levels = Levels(name)
    let rate = value(device, kAudioDevicePropertyNominalSampleRate, Float64(0)) ?? 48_000
    let levels = levels
    let began = now()
    guard
      check(
        AudioDeviceCreateIOProcIDWithBlock(&proc, device, nil) { _, input, time, _, _ in
          levels.add(input, time, rate: rate)
        }, "create mic io proc"),
      check(AudioDeviceStart(device, proc), "start mic")
    else { return nil }
    log("mic opened", at: began, [
      "device": string(device, kAudioObjectPropertyName) ?? "?", "openMs": Double(now() - began) * timebase, "rate": rate,
    ])
  }

  func stop() {
    AudioDeviceStop(device, proc)
    if let proc { AudioDeviceDestroyIOProcID(device, proc) }
    log("mic closed", ["firstCallbackMs": ms(levels.firstCallback)])
  }
}

// ---- MediaRemote

typealias SendToApp = @convention(c) (
  UInt32, CFDictionary?, UnsafeRawPointer?, CFString, UInt32, DispatchQueue, @escaping @convention(block) (UInt32, CFArray?) -> Void
) -> Void
typealias LocalOrigin = @convention(c) () -> UnsafeRawPointer?

let mediaRemote = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_LAZY)
let sendToApp = dlsym(mediaRemote, "MRMediaRemoteSendCommandToApp").map { unsafeBitCast($0, to: SendToApp.self) }
let localOrigin = dlsym(mediaRemote, "MRMediaRemoteGetLocalOrigin").map { unsafeBitCast($0, to: LocalOrigin.self) }

enum Command: UInt32 { case play = 0, pause = 1 }

func send(_ command: Command, to bundleID: String) {
  guard let sendToApp else { return log("error", ["what": "MRMediaRemoteSendCommandToApp missing"]) }
  let sent = now()
  log("sent \(command)", at: sent, ["to": bundleID])
  log("host", at: sent, ["host": sent])
  sendToApp(command.rawValue, nil, localOrigin?(), bundleID as CFString, 0, .global()) { error, statuses in
    log("answered \(command)", [
      "error": error, "statuses": (statuses as? [NSNumber])?.map(\.intValue) ?? [], "to": bundleID,
      "tookMs": Double(now() - sent) * timebase,
    ])
  }
}

/// The same command with the address spelled out: bundle ID, process ID, and optionally the player.
@objc protocol MediaRemoteInits {
  @objc(initWithProcessIdentifier:bundleIdentifier:) func client(pid: Int32, bundleID: String) -> AnyObject
  @objc(initWithOrigin:client:player:) func path(origin: AnyObject?, client: AnyObject?, player: AnyObject?) -> AnyObject
}
typealias SendToPlayer = @convention(c) (
  UInt32, CFDictionary?, AnyObject, UInt32, DispatchQueue, @escaping @convention(block) (UInt32, CFArray?) -> Void
) -> Void

func sendFull(_ command: Command, to bundleID: String, withPlayer: Bool) {
  guard
    let send = dlsym(mediaRemote, "MRMediaRemoteSendCommandToPlayer").map({ unsafeBitCast($0, to: SendToPlayer.self) }),
    let clientClass = NSClassFromString("MRClient"), let pathClass = NSClassFromString("MRPlayerPath"),
    let playerClass = NSClassFromString("MRPlayer") as? NSObject.Type
  else { return log("error", ["what": "MediaRemote classes missing"]) }
  let pid = processes().first { $0.bundleID == bundleID }?.pid ?? 0
  func alloc(_ type: AnyClass) -> MediaRemoteInits {
    unsafeBitCast((type as AnyObject).perform(NSSelectorFromString("alloc")).takeUnretainedValue(), to: MediaRemoteInits.self)
  }
  let client = alloc(clientClass).client(pid: pid, bundleID: bundleID)
  let player = withPlayer ? playerClass.perform(NSSelectorFromString("defaultPlayer"))?.takeUnretainedValue() : nil
  let origin = localOrigin?().map { Unmanaged<AnyObject>.fromOpaque($0).takeUnretainedValue() }
  let path = alloc(pathClass).path(origin: origin, client: client, player: player)
  let sent = now()
  log("sent full \(command)", at: sent, ["path": "\(path)", "to": bundleID])
  send(command.rawValue, nil, path, 0, .global()) { error, statuses in
    log("answered \(command)", [
      "error": error, "statuses": (statuses as? [NSNumber])?.map(\.intValue) ?? [], "to": bundleID,
      "tookMs": Double(now() - sent) * timebase,
    ])
  }
}

// ---- watching state change

var watching = true
func watch() {
  Thread.detachNewThread {
    var outputs: [String: Bool] = [:]
    var devices = ""
    while watching {
      for process in processes() {
        let key = "\(process.bundleID)#\(process.pid)"
        if outputs[key] != process.output {
          if process.output || outputs[key] != nil {
            log("output \(process.output ? "opened" : "closed")", ["bundleID": process.bundleID, "owner": process.owner ?? "-", "pid": process.pid])
          }
          outputs[key] = process.output
        }
      }
      let state = [kAudioHardwarePropertyDefaultInputDevice, kAudioHardwarePropertyDefaultOutputDevice].map { selector -> String in
        guard let id = value(system, selector, AudioObjectID(0)) else { return "none" }
        let rate = value(id, kAudioDevicePropertyNominalSampleRate, Float64(0)) ?? 0
        let streams = objects(id, kAudioDevicePropertyStreams).map { stream -> String in
          let format = value(stream, kAudioStreamPropertyVirtualFormat, AudioStreamBasicDescription())
          return "\(format?.mChannelsPerFrame ?? 0)ch@\(Int(format?.mSampleRate ?? 0))"
        }
        return "\(string(id, kAudioObjectPropertyName) ?? "?") \(Int(rate)) \(streams)"
      }.joined(separator: " | ")
      if state != devices {
        devices = state
        log("devices", ["input|output": state])
      }
      usleep(10_000)
    }
  }
}

// ---- the scenarios

let arguments = CommandLine.arguments
func option(_ name: String) -> String? {
  arguments.firstIndex(of: name).flatMap { $0 + 1 < arguments.count ? arguments[$0 + 1] : nil }
}
func flag(_ name: String) -> Bool { arguments.contains(name) }
func seconds(_ name: String, _ fallback: Double) -> Double { option(name).flatMap(Double.init) ?? fallback }
func wait(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

/// One pretend Dictation: silence the others, hold, put them back.
final class Dictation {
  let mode = option("--mode") ?? "pause"  // observe | pause | listen | mute | mutepause | mutehearpause
  let force = option("--to")?.split(separator: ",").map(String.init)
  var taps: [(owner: String, tap: Tap)] = []
  var groups: [String: [AudioObjectID]] = [:]
  var paused: [String] = []

  func begin() {
    let own = getpid()
    let playing = processes().filter { $0.output && (flag("--any-input") || !$0.input) && $0.pid != own }
    for process in playing {
      let owner = process.owner ?? process.bundleID
      if let force, !force.contains(owner) { continue }
      groups[owner, default: []].append(process.id)
    }
    log("candidates", ["owners": groups.keys.sorted()])

    if mode == "pause" {
      paused = force ?? groups.keys.sorted()
      paused.forEach { send(.pause, to: $0) }
      return
    }
    if mode == "mutepause" { (force ?? groups.keys.sorted()).forEach { send(.pause, to: $0) } }
    for (owner, ids) in groups {
      if let tap = Tap(owner, objects: ids, mute: mode != "listen" && mode != "observe") { taps.append((owner, tap)) }
    }
    if mode == "mutehearpause" || mode == "listen" {
      let deadline = now() + UInt64(400 / timebase)
      var waiting = taps
      while !waiting.isEmpty, now() < deadline {
        waiting.removeAll { owner, tap in
          guard tap.levels.firstSound != 0 else { return false }
          log("heard", at: tap.levels.firstSound, ["owner": owner])
          send(.pause, to: owner)
          paused.append(owner)
          return true
        }
        usleep(1000)
      }
      waiting.forEach { log("not heard", ["owner": $0.owner]) }
    } else if mode == "mutepause" {
      paused = force ?? groups.keys.sorted()
    }
  }

  func end() {
    let keepTap = flag("--keep-tap")
    if !keepTap { taps.forEach { $0.tap.stop() } }
    if mode != "mute", !flag("--no-resume") { paused.forEach { send(.play, to: $0) } }
    if keepTap { wait(1); taps.forEach { $0.tap.stop() } }
  }
}

func run(began: UInt64? = nil) {
  let dictation = Dictation()
  let before = seconds("--before", 1), hold = seconds("--hold", 3), after = seconds("--after", 3)
  let ear = flag("--ear") ? device(uid: option("--ear-device") ?? "BuiltInMicrophone").flatMap { Microphone(device: $0, name: "ear") } : nil
  if began == nil { wait(before) }
  zero = began ?? now()
  log("trigger", at: zero, ["handledMs": Double(now() - zero) * timebase, "host": zero, "mode": dictation.mode])
  dictation.begin()
  let input = flag("--dictate-mic") ? value(system, kAudioHardwarePropertyDefaultInputDevice, AudioObjectID(0)).flatMap { Microphone(device: $0, name: "dictation mic") } : nil
  log("begin returned")
  wait(hold)
  input?.stop()
  log("release")
  dictation.end()
  log("end returned")
  wait(after)
  ear?.stop()
  dictation.taps.forEach { $0.tap.levels.dump() }
  ear?.levels.dump()
}

func finish() {
  watching = false
  log("done")
  exit(0)
}

func permission() {
  let gate = DispatchSemaphore(value: 0)
  log("mic permission", ["status": AVCaptureDevice.authorizationStatus(for: .audio).rawValue])
  AVCaptureDevice.requestAccess(for: .audio) { granted in
    log("mic permission answered", ["granted": granted])
    gate.signal()
  }
  gate.wait()
}

var hotKeyHandler: ((UInt64) -> Void)?
func installHotKey() {
  var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
  InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
    let pressed = UInt64(GetEventTime(event) * 1000 / timebase)
    hotKeyHandler?(pressed)
    return noErr
  }, 1, &spec, nil, nil)
  var reference: EventHotKeyRef?
  let status = RegisterEventHotKey(
    UInt32(kVK_ANSI_P), UInt32(controlKey | optionKey), EventHotKeyID(signature: 0x5052_4F42, id: 1),
    GetApplicationEventTarget(), 0, &reference)
  log("hot key registered", ["status": status])
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
log("launched", [
  "command": arguments.dropFirst().joined(separator: " "), "container": NSHomeDirectory(), "os": ProcessInfo.processInfo.operatingSystemVersionString,
  "sandboxed": ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] ?? "no",
])

switch arguments.dropFirst().first ?? "list" {
case "devices":
  for id in objects(system, kAudioHardwarePropertyDevices) {
    log("device", ["name": string(id, kAudioObjectPropertyName) ?? "?", "uid": string(id, kAudioDevicePropertyDeviceUID) ?? "?"])
  }
  finish()

case "hotkey":
  watch()
  installHotKey()
  hotKeyHandler = { pressed in
    hotKeyHandler = nil
    Thread.detachNewThread { run(began: pressed); finish() }
  }
  app.run()

case "list":
  processes().forEach { log("process", $0.fields) }
  finish()

case "listen":
  Thread.detachNewThread {
    let ear = device(uid: option("--ear-device") ?? "BuiltInMicrophone").flatMap { Microphone(device: $0, name: "ear") }
    wait(seconds("--for", 10))
    ear?.stop()
    ear?.levels.dump()
    finish()
  }
  app.run()

case "mic":
  Thread.detachNewThread {
    watch()
    wait(1)
    let input = value(system, kAudioHardwarePropertyDefaultInputDevice, AudioObjectID(0)).flatMap { Microphone(device: $0, name: "mic") }
    wait(seconds("--for", 4))
    input?.stop()
    wait(seconds("--after", 10))
    finish()
  }
  app.run()

case "permission":
  Thread.detachNewThread { permission(); finish() }
  app.run()

case "run":
  Thread.detachNewThread { watch(); run(); finish() }
  app.run()

case "send":
  Thread.detachNewThread {
    let command = option("--command") == "play" ? Command.play : .pause
    if flag("--pid") || flag("--player") {
      sendFull(command, to: option("--to") ?? "", withPlayer: flag("--player"))
    } else {
      send(command, to: option("--to") ?? "")
    }
    wait(0.4)
    finish()
  }
  app.run()

case "sound":
  Thread.detachNewThread {
    watch()
    wait(1)
    let sound = NSSound(named: "Pop")
    log("sound played", ["played": sound?.play() ?? false])
    wait(seconds("--after", 15))
    finish()
  }
  app.run()

case "watch":
  Thread.detachNewThread { watch(); wait(seconds("--for", 20)); finish() }
  app.run()

default:
  log("error", ["what": "unknown command"])
  finish()
}
