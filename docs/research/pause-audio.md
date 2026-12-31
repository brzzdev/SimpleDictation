# Pausing and resuming other audio

Research for [issue 5](https://github.com/brzzdev/SimpleDictation/issues/5), done on 31 December 2026 against macOS 27.3.1 (26C91), Xcode 27.3 (27C47), and the source commits linked below.

Nothing was built or run. Claims marked **Inferred** follow from the sources but nobody was found stating them. Claims marked **Reported** come from an issue or pull request and were not repeated here. "Header" means the macOS 27.3 SDK.

## Answer

**Recommended: listen to the apps that have audio output open, then send each audible one an explicit pause by name.**

1. Ask Core Audio which processes have output running. If none do, stop there.
2. Put a process tap on those processes to hear whether they are really making sound, and mute them through the same tap while checking.
3. Send an explicit pause to each audible app with the private MediaRemote function `MRMediaRemoteSendCommandToApp`.
4. Remember only the apps that then went silent. When speaking stops, send an explicit play to those apps and no others.

It needs one permission, System Audio Recording. It covers any player that answers the system media controls, with no list of apps to maintain. It uses one private function, so a Mac App Store build could not include step 3.

**Runner-up: the same without step 3.** The tap mutes the other apps for the whole Dictation, and nothing is paused. Every call it makes is public. The cost is that a podcast or video carries on silently, so the owner misses part of it.

The two share all their detection code. The private call can sit behind one small interface, and removing it turns the first into the second. That is what keeps the Mac App Store possible.

Both depend on hands-on tests listed at the end. The most important is whether the MediaRemote call works from a sandboxed app.

## What macOS allows on 27.3

### There is still no public way to do this

- Apple's public media APIs publish the calling app's own playback. `MPNowPlayingInfoCenter` "holds now playing info about the current application" (header, `MediaPlayer.framework/Headers/MPNowPlayingInfoCenter.h`, lines 55 to 57).
- macOS 27 adds a public [Now Playing framework](https://developer.apple.com/documentation/nowplaying). It also only publishes an app's own sessions. Nothing in its macOS interface reads or controls another app (header, `NowPlaying.swiftmodule`).
- MusicKit's `SystemMusicPlayer`, which controls the Music app on iOS, is marked unavailable on macOS (header, `MusicKit.swiftmodule`).
- `AVAudioSession`, which lets an iOS app interrupt other audio, is also unavailable on macOS (header, `AVFAudio.framework/Headers/AVAudioSession.h`, line 31).

### MediaRemote: reading is blocked, sending is not

- From macOS 15.4, the system's `mediaremoted` process checks the caller's entitlements before giving out Now Playing information. This was found by [reading its logs](https://github.com/aviwadhwa2003/LyricFever/issues/94#issuecomment-2746155419), and Apple has not documented it. No mention was found in the [macOS 15.4](https://developer.apple.com/documentation/macos-release-notes/macos-15_4-release-notes), [27](https://developer.apple.com/documentation/macos-release-notes/macos-27-release-notes), or [27.3](https://developer.apple.com/documentation/macos-release-notes/macos-27_3-release-notes) release notes.
- An ordinary app still gets the wrong answer. On macOS 27.0.1, a Hex contributor saw `isPlaying` return false while Brave was playing, but [sending commands still worked](https://github.com/anomalyco/hex/pull/301). **Reported.**
- `MRMediaRemoteSendCommandToApp` sends a command to one app by its bundle ID. On macOS 27.2 it [paused and resumed a browser by name](https://github.com/anomalyco/hex/issues/2825) while Spotify was the Now Playing app, from a process with no entitlements. It also [paused a third-party radio app](https://github.com/anomalyco/hex/issues/3870) that has no AppleScript support. **Reported.**
- The function is still exported by MediaRemote on macOS 27.3.1, checked with `dyld_info`. A [log from 27.3.1](https://github.com/anomalyco/hex/issues/4476) shows Hex pausing a browser. Hex tries the named command first and falls back to the general one, so the log doesn't prove which one worked.
- There is one conflicting report. On macOS 27.0, a developer found that commands sent with a player path [still reached the Now Playing app](https://github.com/ungive/mediaremote-adapter/issues/41). That may be a difference in how the call was made. It needs testing.

### Core Audio can say who has output open, but not who is audible

- `kAudioHardwarePropertyProcessObjectList` lists every process connected to the audio system. For each, `kAudioProcessPropertyBundleID` names it and [`kAudioProcessPropertyIsRunningOutput`](https://developer.apple.com/documentation/coreaudio/kaudioprocesspropertyisrunningoutput) says whether it "is running IO and there is at least one active output stream" (header, `CoreAudio.framework/Headers/AudioHardware.h`, lines 586 to 588 and 1948 to 1969).
- That means an open stream, not sound. Chromium keeps its output open for [10 seconds after a pause](https://github.com/chromium/chromium/blob/a10d450afb8d7950dcd9d93ed7d2bced712db480/third_party/blink/renderer/modules/media/audio/audio_renderer_mixer.cc#L21). A quicker close exists but is [off by default](https://github.com/chromium/chromium/blob/a10d450afb8d7950dcd9d93ed7d2bced712db480/media/base/media_switches.cc#L367-L377).
- Relying on this property alone has already gone wrong. A Hex 4 beta did so, then pressed the media key: it [started videos that were already paused](https://github.com/anomalyco/hex/issues/4505) and [opened Music when nothing was playing](https://github.com/anomalyco/hex/issues/4507). The [fix](https://github.com/anomalyco/hex/pull/4521) names this property as part of the cause.
- The older `kAudioDevicePropertyDeviceIsRunningSomewhere` is weaker still, because it doesn't say which app. An attempt to use it in Hex was [withdrawn by its author](https://github.com/kitlangton/Hex/pull/138) because it started paused media.
- No permission is documented for reading this list, and Hex reads it without one. Whether a sandboxed app sees the full list, with bundle IDs, is not documented. The sandbox profile does allow the Core Audio services (`/System/Library/Sandbox/Profiles/application.sb`, line 728, and `appsandbox-common.sb`, lines 565 to 574, on macOS 27.3.1).

### A process tap can tell whether an app is audible

- `AudioHardwareCreateProcessTap` is public from macOS 14.2 (header, `AudioHardwareTapping.h`, lines 33 to 44). It gives the app a copy of what the chosen processes are playing, so the level shows whether there is sound.
- A tap can also silence what it listens to. With `CATapMutedWhenTapped`, "for the duration of the read activity on the tap no audio is sent to the audio hardware" (header, `CATapDescription.h`, lines 19 to 31).
- It needs `NSAudioCaptureUsageDescription`, and macOS [asks for System Audio Recording permission](https://developer.apple.com/documentation/coreaudio/capturing-system-audio-with-core-audio-taps) the first time.
- There is [no public way to check or request that permission](https://github.com/insidegui/AudioCap/blob/6f609e8ad1b1e11fa0e8edbe91864cb099f00de3/README.md) in advance. Hex checks it with a [private call](https://github.com/anomalyco/hex/blob/c072a864c637d33f7b8cf59216193f51025fd98e/src/meeting/macos.rs#L482-L545). SimpleDictation can avoid that by starting a short tap during first run, so the prompt never appears in the middle of a Dictation.

## The methods compared

| Method | How it knows something is playing | Permission | Sandbox | Mac App Store |
| --- | --- | --- | --- | --- |
| **Tap, then pause by name** (recommended) | Hears it | System Audio Recording | Likely, untested | No: private call |
| **Tap that mutes** (runner-up) | Hears it | System Audio Recording | Likely: a sandboxed sample exists | Likely, App Review decides |
| `mediaremote-adapter` | Reads the exact state for each app | None found | Unproven | No: private framework |
| Media key | It doesn't: the key is a toggle | Control of other apps, see below | Permission works, with a much harsher prompt on 27.3 | Uncertain |
| AppleScript | Asks Music or Spotify directly | Automation, once for each app | Yes, with extra entitlements | Music likely, Spotify doubtful |
| Mute or lower the output device | It doesn't need to | None | Likely | Likely |

[App Review Guideline 2.5.1](https://developer.apple.com/app-store/review/guidelines/#software-requirements) (last updated 16 October 2026) says "Apps may only use public APIs". That rules out both MediaRemote methods. No method is certain to pass, because only App Review decides.

### How each one covers the apps in the question

| App | Tap, then pause by name | AppleScript | Media key |
| --- | --- | --- | --- |
| Music | Expected, not found tested | Yes | Yes, if it is the Now Playing app |
| Spotify | Expected, not found tested | Yes | Yes, if it is the Now Playing app |
| Chromium browsers | Reported working in Helium, and in Brave with the older general command | No playback commands | Yes, if it is the Now Playing app |
| Safari | Expected, not found tested | No playback commands | Yes, if it is the Now Playing app |
| Apple Podcasts | Expected, not found tested | No: the app has no scripting dictionary | Yes, if it is the Now Playing app |
| Other podcast and radio apps | Yes, if they use the system media controls | Only if they support it | Yes, if it is the Now Playing app |

- Chromium [enables the system pause and play commands separately](https://github.com/chromium/chromium/blob/a10d450afb8d7950dcd9d93ed7d2bced712db480/components/system_media_controls/mac/remote_command_center_delegate_cocoa.mm#L61-L91), so an explicit pause reaches the page as a pause.
- Safari plays through a helper called `com.apple.WebKit.GPU`. Core Audio reports that name, so the app has to work out that it belongs to Safari. Hex does this [by the helper's display name](https://github.com/anomalyco/hex/blob/c072a864c637d33f7b8cf59216193f51025fd98e/src/microphone_activity/catalog.rs#L136-L140), and Safari web apps needed [separate handling](https://github.com/anomalyco/hex/issues/4063). WebKit does [register the browser as the parent app](https://github.com/WebKit/WebKit/blob/c7cfefc10c2addf339e834d7b8dcc385e5e98632/Source/WebCore/platform/audio/cocoa/MediaSessionManagerCocoa.mm#L499-L503) with MediaRemote.
- Chromium browsers also play through helpers, with names such as `com.example.browser.helper`, which have to be mapped back to the browser.

## Each method in detail

### Tap, then pause by name (recommended)

Hex's current macOS app does this for browsers. It listens for 300 ms, [sends an explicit pause by name, and checks that the sound stopped](https://github.com/anomalyco/hex/blob/c072a864c637d33f7b8cf59216193f51025fd98e/src/audio/browser_media.rs#L95-L136). Only that proof allows a play afterwards. An open request asks for the [same treatment for every audible app](https://github.com/anomalyco/hex/issues/3870), which is what is recommended here.

Hex's version is slow. Users report [about a second](https://github.com/anomalyco/hex/issues/4476) before a browser stops, so its sound gets into the start of the text. The causes are a 300 ms wait before starting, AppleScript running first, and 300 ms of listening before the pause is sent.

Three changes should help. All are **Inferred** and need testing:

- Use `CATapMutedWhenTapped` for the check, so the sound stops as soon as the tap starts and well before the app has paused.
- Send the pause immediately. An explicit pause can't start anything, so there is no need to wait for proof first. The proof only matters for the later play.
- Keep the muting tap on any app that doesn't pause. It would then be silenced for that Dictation instead of talking over it.

Rules worth keeping from Hex:

- Never send the play/pause toggle.
- Leave alone any app that is also using the microphone, because [it is probably a call](https://github.com/anomalyco/hex/blob/c072a864c637d33f7b8cf59216193f51025fd98e/src/audio/browser_media.rs#L96-L99). `kAudioProcessPropertyIsRunningInput` shows this.
- If the app can't tell, do nothing. That includes a refused permission.
- After a long Dictation, a paused browser has closed its output, so silence from the tap [doesn't mean it has gone](https://github.com/anomalyco/hex/pull/365).
- If the browser tab was closed during the Dictation, a play can start something else. Hex checks and [pauses again](https://github.com/anomalyco/hex/blob/c072a864c637d33f7b8cf59216193f51025fd98e/src/audio/browser_media.rs#L181-L184).

Sandbox: the system's sandbox profile lets every sandboxed app contact `com.apple.mediaremoted.xpc` (`application.sb`, line 656, on macOS 27.3.1). That makes it likely to work, but no sandboxed app was found that proves it. Hex's current macOS build is [not sandboxed](https://github.com/anomalyco/hex/blob/c072a864c637d33f7b8cf59216193f51025fd98e/.github/release/hex.entitlements). The profile itself warns that it can change without notice.

### Tap that mutes (runner-up)

This uses the same detection, then holds the muting tap until speaking stops. Because it acts on processes and not on the output device, it should also work on USB interfaces with no volume control. A Handy contributor [built a prototype](https://github.com/cjpais/Handy/issues/998) that lowers other apps this way for that reason.

The third-party sample [AudioCap](https://github.com/insidegui/AudioCap/blob/6f609e8ad1b1e11fa0e8edbe91864cb099f00de3/AudioCap/AudioCap.entitlements) runs taps with the sandbox on, using only the audio input entitlement. SimpleDictation needs that entitlement anyway for the microphone.

If the app crashes, macOS should remove a private tap with the process, so sound would come back. **Inferred.** That is safer than changing the system volume, which stays changed.

### mediaremote-adapter

[This project](https://github.com/ungive/mediaremote-adapter/tree/9e9dcbe4f05e322a35e818c256b3e960c3a74f28) (BSD 3-Clause) runs MediaRemote inside `/usr/bin/perl`. macOS treats that as an Apple program and [lets it read Now Playing information](https://github.com/ungive/mediaremote-adapter/blob/9e9dcbe4f05e322a35e818c256b3e960c3a74f28/README.md#why-this-works). Version 0.9.1 came out on 27 November 2026, and its README says it was last tested on macOS 27.0.

It is the most exact way to know what is playing. It reads the state of [one named app](https://github.com/ungive/mediaremote-adapter/blob/9e9dcbe4f05e322a35e818c256b3e960c3a74f28/README.md#L209-L211) even when another is the Now Playing app, and no permission prompt was found. It can't yet [send a command to a named app](https://github.com/ungive/mediaremote-adapter/issues/48).

It is not recommended, because:

- It depends on a loophole. Apple closed the direct route in 15.4 and could close this one.
- Apple has said since macOS 10.15 that [future versions won't include Perl by default](https://developer.apple.com/documentation/macos-release-notes/macos-catalina-10_15-release-notes).
- It adds a third-party framework, a script, and a new process for each check.
- In a sandboxed app, Perl would run inside the same sandbox. The profile allows starting programs in `/usr/bin` (`application.sb`, lines 569 to 574), but nobody was found reporting whether the whole thing works.

If the owner doesn't want to grant System Audio Recording, this is the alternative to try.

### Media key

An app can post a play/pause key press, as [the Swift version of Hex does](https://github.com/kitlangton/Hex/blob/3e300721b8784ea19ede0359d8fbcca94cfb6a04/Hex/Clients/RecordingClient.swift#L317-L341). It is a toggle, so pressing it when nothing is playing starts something, and macOS chooses which app receives it. Another method has to say whether something is playing, and even then the wrong app may answer.

macOS 27.3 also makes it much more expensive to ask for. Apple split the old setting into Accessibility and [System & App Protection Override](https://developer.apple.com/documentation/macos-release-notes/macos-27_3-release-notes). Its [support page](https://support.apple.com/en-us/149699) tells people that the second one can let an app "fully control your Mac and apps". A sandboxed app's developer [reports](https://developer.apple.com/forums/thread/860768) that permission to post events now sits there, that asking for it shows no prompt, and that choosing single apps isn't enough. The thread is mostly about blocking key presses, and Apple's reply didn't dispute it. Another developer [reports the same check failing](https://developer.apple.com/forums/thread/866283) on 27.3.1 in a sandboxed app, with no answer yet.

### AppleScript

Music and Spotify can be asked for their `player state` and told to `pause` or `play`. The answer is exact, and both versions of Hex use it. Browsers and Apple Podcasts can't be controlled this way.

- macOS asks for Automation permission separately for each app.
- In the sandbox, the usual Automation entitlement isn't enough. Apple's [entitlement guide](https://developer.apple.com/library/archive/documentation/Miscellaneous/Reference/EntitlementKeyReference/Chapters/AppSandboxTemporaryExceptionEntitlements.html) says an app must also name its targets, either as `scripting-targets` or as a temporary exception. The Swift version of Hex has [only the first entitlement](https://github.com/kitlangton/Hex/blob/3e300721b8784ea19ede0359d8fbcca94cfb6a04/Hex/Hex.entitlements), and a user's log shows macOS [blocking its message to VLC](https://github.com/kitlangton/Hex/issues/277).
- Music supports the better option: its scripting dictionary puts these commands in the `com.apple.Music.playback` group (`sdef /System/Applications/Music.app`). Spotify probably needs a temporary exception, which Apple asks developers to justify to App Review. Whether Spotify offers a scripting group was not checked.
- Naming an app that isn't running can [launch it](https://github.com/kitlangton/Hex/issues/277). Check that it is running first.

Keep this as a fallback for Music and Spotify, and only add it if pausing by name fails for them.

### Muting or lowering the output device

This is public, simple, and instant, but it leaves a podcast running. It also changes a setting that belongs to the owner, so a crash can leave the Mac silent.

- Some outputs can't be muted. Handy users report this for [USB interfaces and multi-output devices](https://github.com/cjpais/Handy/issues/998), with nothing shown to say it failed.
- Hex users report [speakers staying muted](https://github.com/kitlangton/Hex/issues/220).
- It mutes SimpleDictation's own start and stop sounds too.

The muting tap avoids all three.

## What Hex and Handy do

| App | What it does on macOS | Known problems |
| --- | --- | --- |
| [Hex, Swift version](https://github.com/kitlangton/Hex/blob/3e300721b8784ea19ede0359d8fbcca94cfb6a04/Hex/Clients/RecordingClient.swift#L1240-L1301) (sandboxed) | Off by default. Tries MediaRemote, then AppleScript for Music, Spotify, and VLC, then the media key. | It asks MediaRemote whether something is playing, which has been blocked since 15.4, so the first and last steps should never run (**Inferred**). Users report that [pausing doesn't work](https://github.com/kitlangton/Hex/issues/170), and that [short key presses cause a stutter](https://github.com/kitlangton/Hex/issues/239). |
| [Hex, current version](https://github.com/anomalyco/hex/blob/c072a864c637d33f7b8cf59216193f51025fd98e/src/audio/recording_environment.rs#L400-L436) (not sandboxed) | Offers mute, pause, lower, or nothing. Pausing uses AppleScript for Music, Spotify, and VLC. An experimental switch adds browsers with the tap and named commands. | [Slow with browsers](https://github.com/anomalyco/hex/issues/4476), and [apps not on its lists aren't paused](https://github.com/anomalyco/hex/issues/3870). |
| Hex 4 beta | [AppleScript only](https://github.com/anomalyco/hex/pull/4521), after the media key caused the faults above. | [Browser pausing is missing](https://github.com/anomalyco/hex/issues/4762). |
| [Handy](https://github.com/cjpais/Handy/blob/cbde284ecdd9c157a9fea81ee7459b4967f9d840/src-tauri/src/managers/audio.rs#L862-L900) (not sandboxed) | Mutes the output device, off by default. It doesn't pause. It keeps the earlier mute state and restores it. | [No effect on some outputs](https://github.com/cjpais/Handy/issues/998). An open [pull request to add pausing](https://github.com/cjpais/Handy/pull/1028) reads the state through Perl and sends the media key. |

All three projects are MIT licensed, so this code can be borrowed with its notice.

## Bluetooth headsets

**Starting a Bluetooth headset's microphone makes everything it plays sound worse until the microphone stops.** Apple says that when an app uses the headset's microphone, ["audio quality and volume are reduced"](https://support.apple.com/en-us/102217), because Bluetooth switches to a mode for speaking and listening at once.

- The size of the drop depends on the headset. **Reported:** AirPods fell to [24 kHz on macOS 27.2](https://github.com/anomalyco/hex/issues/3416), and a OnePlus headset to [16 kHz in mono on 27.3](https://github.com/anomalyco/hex/issues/4453).
- AirPods 4 and AirPods Pro 2 gained [better recording on Mac](https://www.apple.com/newsroom/2025/06/airpods-now-more-versatile-with-studio-quality-audio-recording-and-camera-remote/) with macOS 26. The public setting that asks for it is on `AVAudioSession`, which macOS doesn't have. Hex gets 48 kHz in both directions with [undocumented Core Audio properties](https://github.com/anomalyco/hex/pull/3421), as an experiment that is off by default. That isn't worth copying for v1.
- Pausing hides most of the change, since nothing else is playing. The start and stop sounds will still sound poor.
- **A start sound alone can cause the switch.** If the headset is the Mac's default input, playing a sound through it can put it in call mode [even when recording from the built-in microphone](https://github.com/anomalyco/hex/issues/4453). That reporter's headset then stayed there. **Reported.**
- Close the microphone before sending play, so that music doesn't start in call mode. **Inferred.** Headsets may take a moment to switch back.
- Avoid Apple's voice processing on the input. By design it [lowers other apps' sound](https://developer.apple.com/documentation/avfaudio/avaudioinputnode/voiceprocessingotheraudioduckingconfiguration).

The simple way to avoid the drop is to use the Mac's own microphone with Bluetooth headphones, which is [Handy's advice](https://github.com/cjpais/Handy/blob/cbde284ecdd9c157a9fea81ee7459b4967f9d840/README.md#bluetooth-headset-microphones-macos).

## What this means for other tickets

- **[Issue 4](https://github.com/brzzdev/SimpleDictation/issues/4) and [issue 13](https://github.com/brzzdev/SimpleDictation/issues/13), shortcuts and permissions:** the macOS 27.3 change matters far more to these than to pausing. Pasting with a posted ⌘V and swallowing key presses may both need System & App Protection Override. Pausing shouldn't add to that, so it should not use the media key. System Audio Recording joins the list of permissions to ask for in first run.
- **[Issue 13](https://github.com/brzzdev/SimpleDictation/issues/13), sandbox:** nothing found here rules the sandbox out. The MediaRemote test below decides it.
- **[Issue 14](https://github.com/brzzdev/SimpleDictation/issues/14), how pausing works:** the choices left are whether System Audio Recording is an acceptable permission, whether to mute an app that won't pause, and what to do if the sandbox test fails. When it can't tell, it should do nothing.
- **Tapping fn:** wait until a press counts as a Dictation before pausing, or a stray tap will make music stutter. Hex has this [reported as a fault](https://github.com/kitlangton/Hex/issues/239).
- **Microphone with no picker:** this means a headset set as the Mac's input always drops to call quality while recording.

## What still needs a hands-on test

In a signed, sandboxed test app on macOS 27.3:

1. Does `MRMediaRemoteSendCommandToApp` pause and resume Music, Spotify, Safari, a Safari web app, Chrome, Apple Podcasts, and one other podcast app? Repeat with two of them playing. If this fails only in the sandbox, issue 13 has to weigh the sandbox against pausing.
2. Does the Core Audio process list show other apps and their bundle IDs?
3. Does a process tap work, and what do the permission prompt and any recording indicator look like? What does the tap return when permission is refused?
4. Does `CATapMutedWhenTapped` cut the sound quickly and cleanly while still reporting the level? Measure the time from key press to silence, on speakers, Bluetooth, and a USB output.
5. How long does each app keep its output open after a pause? Check that an app paused just before a Dictation is not resumed.
6. Do a browser call and a paused tab stay untouched?
7. Does sound come back if the app is killed in the middle of a Dictation?
8. With the owner's headset, how long does it take to leave call mode after the microphone closes, and does the start sound cause the switch by itself?
