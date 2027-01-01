import AppKit
import AVFoundation
import MediaPlayer

/// Plays a tone at -100 dBFS, which nobody can hear, and answers the system media controls.
let engine = AVAudioEngine()
var phase = 0.0
let source = AVAudioSourceNode { _, _, frames, list in
  for buffer in UnsafeMutableAudioBufferListPointer(list) {
    let data = buffer.mData!.assumingMemoryBound(to: Float.self)
    var p = phase
    for i in 0..<Int(frames) { data[i] = Float(sin(p) * 0.00001); p += 0.05 }
  }
  phase += 0.05 * Double(frames)
  return noErr
}
engine.attach(source)
engine.connect(source, to: engine.mainMixerNode, format: AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))

func say(_ text: String) { print(text, mach_absolute_time()); fflush(stdout) }
func set(_ playing: Bool) {
  if playing { try! engine.start() } else { engine.pause() }
  MPNowPlayingInfoCenter.default().playbackState = playing ? .playing : .paused
  MPNowPlayingInfoCenter.default().nowPlayingInfo = [
    MPMediaItemPropertyTitle: "Silent probe", MPNowPlayingInfoPropertyPlaybackRate: playing ? 1.0 : 0.0,
  ]
}
let commands = MPRemoteCommandCenter.shared()
commands.playCommand.addTarget { _ in say("play received"); set(true); return .success }
commands.pauseCommand.addTarget { _ in say("pause received"); set(false); return .success }
commands.togglePlayPauseCommand.addTarget { _ in say("toggle received"); return .success }
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
set(true)
say("started")
DispatchQueue.main.asyncAfter(deadline: .now() + 90) { exit(0) }
app.run()
