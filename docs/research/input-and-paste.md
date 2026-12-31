# What the shortcuts and pasting need on macOS 27

Research for [Find out what shortcuts and pasting need in a sandboxed app](https://github.com/brzzdev/SimpleDictation/issues/4), 31 December 2026. The current release is macOS 27.3.1.

## Short answer

**Nothing agreed for v1 rules out the App Sandbox, as long as the app ships with a Developer ID.** Finding the focused text field needs one extra sandbox exception, which other sandboxed apps use but Apple doesn't support. The Mac App Store is different: a store edition would probably have to give up pasting.

- **fn as the Hold Shortcut needs the widest permission macOS has.** On 27.3 it is called System & App Protection Override, and the user must choose the full version. The narrower "Choose Apps" version leaves fn dead.
- **Stopping macOS's own use of fn is not settled.** Asking the user to set "Press 🌐 key to" to "Do Nothing" is the only documented way. Dropping one particular key event may also work, and needs a test on a real keyboard.
- **⌥Space and Escape need no permission**, and other apps don't receive them.
- **Pasting uses the same permission as fn.** Leaving the text on the clipboard needs none.
- **Focus detection can say "this is a text field" more reliably than "there is no text field".** Chrome and Electron apps often report nothing. The app should always paste, always leave the text on the clipboard, and say "copied" only when it is sure.

| Feature | Permission | In the sandbox | Certainty |
| --- | --- | --- | --- |
| fn held, released, tapped, or used with another key | System & App Protection Override, in full | Works | Reported on 27.3; Hex ships it sandboxed |
| Stopping macOS's own fn action | None, if the user changes the setting | The app can read the setting, not change it | Reading and writing inferred from the sandbox profile |
| ⌥Space | None | Works | Reported in another sandboxed app; not measured on 27.3 |
| Escape during a Dictation | None | Should work | Inferred from the same function |
| ⌘V into the app in front | The same override | Works | Hex ships it; Reported on 27.0 |
| Text left on the clipboard | None | Works | Confirmed |
| Focused field, and whether it is a password field | The same override | Fails unless one exception is added | Reported on 27.0; untested on 27.3 |

**Confirmed** means Apple's documentation, an SDK header, or source code says so. **Reported** means another developer measured or described it. **Inferred** means I worked it out from those. **Untested** means nobody has shown it. No app was built or run for this research.

## Permissions

### What changed in 27.3

macOS 27.3 split the old Accessibility permission in two ([release notes][rn273], [Apple's announcement][news]). Both facts below are **Confirmed**.

- **Accessibility** is now for assistive apps, such as screen readers and voice control tools.
- **System & App Protection Override** is for everyone else. Permissions granted before 27.3 stay in effect.

A dictation app falls in the second group. The list of assistive apps built into 27.3.1 names five, and none is a dictation app (read from the system's own `BuiltInSubjectLists.plist`). Apple says assistive apps can request an entitlement, with details "available soon". Whether Apple would give it to a dictation app is unknown.

### What the user sees

[Apple's support page][s149699] describes the steps (**Confirmed**):

1. Open System Settings → Privacy & Security → System & App Protection Override, and add the app with **+**.
2. Choose between selected apps and bypassing the protections completely.
3. For the full version, tick five warnings: Read, Change, Delete, and Export All Your Data; View Hidden and Recently Deleted Photos; Browse As You on Websites; Control Your Mac, Apps, and Settings; and Monitor Everything You Do.
4. Confirm, enter the password, and choose Modify Settings.

To move from selected apps to the full version, the user has to remove the app and add it again.

macOS then shows an indicator while an app is [actively using the override][s148830]. How often it would show for this app is **untested**.

- The usual prompt call [showed nothing and didn't add the app to the list][tw2056] on a 27.3 beta. The app has to explain the steps and open the right pane itself. **Reported.**
- The pane [refuses an app dragged onto it][hex2565]. **Reported.**
- These warnings put people off. One Hex user [stopped and uninstalled][hex4233] on reading them.

The app also needs the microphone permission, which is a separate and ordinary prompt.

### "Choose Apps" isn't enough for fn

EnviousWispr [measured both versions on a 27.3 beta][ew-probe] with real key presses (**Reported**):

| | Choose Apps | Full override |
| --- | --- | --- |
| `AXIsProcessTrusted()` | True | True |
| Event tap sees a modifier key on its own | **No** | Yes |
| Carbon shortcuts, such as ⌃⌥⇧P | Yes | Yes |
| Paste into a chosen app | Yes | Yes |
| Paste into any other app | Not tested there; [silently dropped][tw2054] in TypeWhisper's test | Yes |

[VoiceInk][vi1089], [FluidVoice][fv1393], [Hex][hex4233], and [MacWhisper][macwhisper] describe the same problem. Hex users still report it on 27.3 and 27.3.1.

`AXIsProcessTrusted()` can't tell the two apart, and the 27.3 SDK header, `AXUIElement.h`, now says so: it returns true if the user "may have allowed it to access at least one application". The new `kAXTrustedCheckTargetAllApplications` value asks about all applications. **Confirmed.** The app should check that and `CGPreflightPostEventAccess()`, and shouldn't store the answer.

The post-event check [can keep its old answer until the app restarts][hex2565], so setup should offer to relaunch. **Reported.**

### One grant covers everything

- An event tap that can block events needs the Accessibility-type permission. A listen-only tap needs Input Monitoring. Sending events is checked separately ([WWDC19][wwdc]). **Confirmed** for older versions of macOS.
- On 27.3, the full override [turned on listening and sending together][ew-probe]. **Reported.** The app shouldn't need to ask for Input Monitoring as well. Hex does ask, and has an [open complaint about it][hexswift171].

### Does it survive an update?

Yes, if every version has the same bundle identifier and is signed by the same Developer ID team. macOS stores the app's [designated requirement][tn3127] and checks each new version against it. **Confirmed.** Ad hoc builds lose the permission each time. [SimpleScroll's research][scroll] covers this in detail. A Sparkle update on 27.3 is **untested**.

## fn

### Detecting it

- fn arrives as a `flagsChanged` event with key code 63, `kVK_Function`. The `maskSecondaryFn` flag shows whether it is down. **Confirmed** by the SDK headers.
- **Check the key code, not only the flag.** Arrow keys [set the same flag][ew-fn]. Hex has [a function that handles this][hex-fn].
- fn can't be registered as an ordinary shortcut, because Carbon needs a normal key. An event tap is the only public way to both see it and block other events.
- fn works [only on Apple keyboards][handy-readme]. Other keyboards handle it internally and send nothing. Handy at first [accepted the shortcut without saying so][handy1925].
- fn still works while a password field has the keyboard, because macOS hides key presses from taps then but [not modifier changes][handy-secure]. **Reported.**

Hold, tap, and use with another key are all worked out by the app from timing. [Hex's rules][hex-semantics] are a good starting point: for a modifier on its own, releasing it or pressing another key within 0.3 seconds discards the recording. After that, Hex ignores other keys. The map says fn with another key inserts nothing, so this app should cancel whenever another key is pressed while fn is held.

### Stopping macOS's own action

Settings → Keyboard has "Press fn key to" or "Press 🌐 key to", with four choices: change input source, show emoji and symbols, start dictation, or do nothing ([Apple][kbd]). Choosing "Press Fn Twice" as the Dictation shortcut [changes that setting too][dictation]. **Confirmed.**

| Method | What is known | Verdict |
| --- | --- | --- |
| Ask the user to choose "Do Nothing" | Documented and reliable. The app can read `AppleFnUsageType` from `com.apple.HIToolbox` to see whether it is needed. That key is undocumented | **Use this** |
| Block fn itself in the event tap | [OpenWhispr][ow-globe] and [Google's Jot][jot] say it doesn't stop the action. Blocking it also [breaks fn with Delete and the arrow keys][handy1767] in Handy | Don't |
| Block key code 179 | A quick tap sends this extra key event after fn is released, and [a hold didn't][ew-179], in a test of three taps and one hold. Stella [blocks only that event][stella] for 250 ms after release, and says that stops the emoji picker. Its pull request records no test on a real keyboard | **Test first** |
| Change the setting from the app with `TISUpdateFnUsageType` | Private. The change stays after the app quits or crashes, so the key can be left doing nothing | Don't |

If a hold never sends key code 179, holding fn may not trigger macOS's action at all, and only taps would matter. That rests on one report, so it needs the same test. Getting this wrong is costly: in OpenWhispr, the emoji picker [took the focus and received the text][ow726].

### Lessons from Hex and Handy

| | Hex, Swift version | Handy |
| --- | --- | --- |
| Sandboxed | [Yes][hex-ent] | [No][handy-ent] |
| Event tap | [Active, at the HID level][hex-tap] | [Active, at the session level][hk-tap] |
| fn | [Passed on to macOS][hex-pass] | [Blocked when it is the shortcut][hk-block] |
| Open problems | [fn doesn't work for some users][hexswift184] | [Side mouse buttons blocked][handy1758]; [input freezes if the permission is removed while it runs][handy1281] |

The Swift version of Hex is no longer maintained. Its [Rust replacement][hexrust-ent] isn't sandboxed.

What this app should do:

- Use a session-level tap for keys and modifiers only. Leave mouse events out.
- Keep the callback fast and on its own thread, and turn the tap back on when macOS reports it disabled. macOS can also [disable it silently after sleep][hex-sleep].
- Remove the tap as soon as the permission goes away.
- Don't check the tap's state in a tight loop. Handy's 100 ms check was blamed for [a kernel panic][handy1827].

TypeWhisper's source says the sandbox stops taps from blocking events. That conflicts with Hex, and with [SimpleShot's measurement][shot] of a sandboxed tap blocking keys on 27.3, so I don't rely on it.

## ⌥Space and Escape

Use Carbon's [`RegisterEventHotKey`][carbon-kit], as most Mac apps do.

- It asks for no permission, and SimpleShot [measured it working in the sandbox on 27.3][shot] with ⌘⇧ shortcuts. **Confirmed** for those.
- The app in front doesn't receive the keys, so ⌥Space doesn't type a space. TypeWhisper [describes its Carbon shortcuts the same way][tw-readme]. **Reported.**
- It reports both press and release, and has allowed a key with no modifiers since Mac OS X 10.3, so Escape on its own is allowed. **Confirmed** by `CarbonEvents.h`.
- Success doesn't mean the shortcut is free. Several apps can register the same one, and [both can act on it][shot]. The user must turn off ⌥Space in Handy, or in any launcher that uses it.

**⌥-only shortcuts broke once.** On macOS 15.0 and 15.1, sandboxed apps couldn't register them. Apple [reversed that in 15.2][fb552], and the KeyboardShortcuts library [limits its workaround to those two versions][ks]. TypeWhisper's sandboxed store build [dictated with ⌥Space][tw2287] in December 2026, though it doesn't say on which macOS. It still needs a test on 27.3.

**Register Escape only while recording or transcribing.** In Handy, a very short recording once [left Escape registered][handy2164], and no other app received it until Handy was quit. Tie registration to the state of the Dictation, so every way of ending one also removes it.

**While a password field has the keyboard, sources disagree.** Handy's source says [Carbon shortcuts still work][handy-secure]. Another developer says [single keys and ⌥-only shortcuts don't][ks176]. **Untested on 27.3.**

## Pasting and the clipboard

Put the text on the clipboard, then send ⌘V with `CGEvent.post`. Sandboxed Hex [does exactly this][hex-paste].

- A sandboxed test app on 27.0 [was allowed to send events][moonlight]. **Reported.** Apple's engineers have said the permission for sending events works with the sandbox, but I could read only a search excerpt of [that thread][f789896].
- **A blocked ⌘V gives no error.** The app can't tell whether the text arrived, which is another reason to leave it on the clipboard.
- Writing to the clipboard needs no permission. macOS's clipboard alert is about apps that *read* it without the user pasting (`NSPasteboard.h`). **Confirmed.** This app never needs to read it.
- Leaving the result there also avoids restoring the old contents. Hex does that after a delay, and an app that pastes slowly [can get the wrong text][handy502].
- By default, Universal Clipboard can offer the text to the user's other devices. `NSPasteboard`'s `currentHostOnly` option keeps it on the Mac. Worth deciding.
- Find the key that types "v" in the current layout, since [Dvorak and others move it][handy1904], and make sure no shortcut keys are still held when ⌘V is sent.

## Focus and password fields

### The sandbox blocks this by default

The Accessibility API gives the focused element, its role, and whether it is a [secure text field][securefield]. In a sandboxed app, the request fails with error -25204 even after the user grants permission, because the sandbox blocks the connection to `com.apple.axserver` ([developer forum report on 27.3.1][f866283]). Apple lists ["use of accessibility APIs in assistive apps"][sandbox] as incompatible with the sandbox. Hex's own fallback that uses this API probably never works (**Inferred**).

One entitlement fixes it:

```xml
<key>com.apple.security.temporary-exception.mach-lookup.local-name</key>
<array>
  <string>com.apple.axserver</string>
</array>
```

It must be `local-name`. The more common `global-name` version doesn't work.

- Moonlight [measured the failure, then success with the exception][moonlight], on 27.0. **Reported.**
- Kalam, a sandboxed dictation app, [added it in December 2026][kalam] and checked it in TextEdit, an Electron app, and Chrome. **Reported.**
- [Tinkle][tinkle] and [Noodle][noodle] ship with it.

Apple doesn't support this, so an update could break it. If that happened, the app would lose only focus detection. Developer ID apps don't go through App Review, and the app already needs a similar exception [for Sparkle][shot].

### How far to trust the answer

- Ask the app in front, not the whole system. The system-wide request [fails under a "Choose Apps" permission][tw2054]. **Reported.**
- **"No focused field" doesn't mean there isn't one.** Chrome and Electron apps [name the window but no field][hexrust-target] until an assistive app switches on their full accessibility information. [Electron documents a switch for this][electron], but it has a performance cost.
- `IsSecureEventInputEnabled()` needs no permission, but it is true when *any* app has turned secure input on, including Terminal. **Confirmed** by its header. Treat it as a hint, not as proof of a password field.

| What the app finds | What it should do |
| --- | --- |
| A text field | Paste |
| A password field | For [the decision ticket](https://github.com/brzzdev/SimpleDictation/issues/13) |
| Something that clearly isn't text, such as a Finder list | Leave it on the clipboard, and the Pill says "copied" |
| Nothing, an error, or something unfamiliar | Paste, and leave it on the clipboard |

## The Mac App Store

The store requires the sandbox ([guideline 2.4.5][guidelines]). Pasting is the larger problem:

- TypeWhisper's sandboxed store edition was approved in version 1.8, then [rejected in 1.9.0][tw2287] for using the Accessibility permission to paste. Its developers say Apple accepts that permission only for features that improve accessibility. **Reported.**
- The replacement copied the text and used Input Monitoring for fn. A later change inserts text through [the Services menu][tw2323] instead.
- The `com.apple.axserver` exception would also need App Review's approval, which seems unlikely (**Inferred**).

So v1 doesn't rule out the store, but a store edition would be a different product: copy only, or inserted through Services. Keeping pasting and focus detection separate from the rest of the app is enough preparation.

## If the user refuses the override

Without it, ⌥Space, Escape, recording, and copying should all still work. fn, pasting, and focus detection wouldn't. **Inferred** from the table at the top.

Input Monitoring is a smaller permission that might allow fn without blocking anything, with the user pasting by hand. That is **untested** on 27.3.

## What still needs a hands-on test

Use a sandboxed app, signed with a Developer ID and notarised, on 27.3.1.

1. **fn on a real keyboard.** Tap, double-tap, and hold it with each of the four settings. Does blocking key code 179 stop macOS's action? Do 🌐E, fn-Delete, and fn with the arrows still work? Events sent by software don't show this.
2. **The `com.apple.axserver` exception.** Read the focused field in TextEdit, Safari, Chrome, an Electron app, Terminal, Finder, and a password field.
3. **⌥Space and Escape.** Check that nothing reaches the app in front, including while a password field has the keyboard.
4. **Pasting.** Send ⌘V after the full override, including into a password field. Does the app need to restart after permission is granted?
5. **Permission checks.** Does the full override cover the tap without Input Monitoring? Does the new 27.3 check tell "Choose Apps" from the full version?
6. **A Sparkle update.** Does the permission survive?
7. **Input Monitoring alone.** Can a listen-only tap see fn?
8. **The indicator.** When does macOS show it, and for how long?

Whether Apple would treat this as an assistive app is a question for Apple, not a test.

## Sources I couldn't read in full

Apple's developer forums refused automated reading, apart from thread 866283. I saw only search excerpts of [789896][f789896], about sending events, and [794253][f794253], where a reply says accessibility APIs aren't supported in sandboxed apps.

[carbon-kit]: https://github.com/sindresorhus/KeyboardShortcuts/tree/772133d9dbe800fdac0473226822994c5c162c58/Sources/KeyboardShortcuts
[dictation]: https://support.apple.com/guide/mac-help/use-dictation-mh40584/mac
[electron]: https://github.com/electron/electron/blob/54b8578b4db6f629df14f2ee884235863ef710c8/docs/tutorial/accessibility.md
[ew-179]: https://github.com/saurabhav88/EnviousWispr/issues/1987#issuecomment-5229243241
[ew-fn]: https://github.com/saurabhav88/EnviousWispr/issues/1987#issuecomment-5229243241
[ew-probe]: https://github.com/saurabhav88/EnviousWispr/issues/4923#issuecomment-7440221678
[f789896]: https://developer.apple.com/forums/thread/789896
[f794253]: https://developer.apple.com/forums/thread/794253
[f866283]: https://developer.apple.com/forums/thread/866283
[fb552]: https://github.com/feedback-assistant/reports/issues/552
[fv1393]: https://github.com/altic-dev/FluidVoice/issues/1393
[guidelines]: https://developer.apple.com/app-store/review/guidelines/
[handy-ent]: https://github.com/cjpais/Handy/blob/cbde284ecdd9c157a9fea81ee7459b4967f9d840/src-tauri/Entitlements.plist
[handy-readme]: https://github.com/cjpais/Handy/blob/cbde284ecdd9c157a9fea81ee7459b4967f9d840/README.md#L158-L162
[handy-secure]: https://github.com/cjpais/Handy/blob/cbde284ecdd9c157a9fea81ee7459b4967f9d840/src-tauri/src/secure_input.rs#L1-L17
[handy1281]: https://github.com/cjpais/Handy/issues/1281
[handy1758]: https://github.com/cjpais/Handy/issues/1758
[handy1767]: https://github.com/cjpais/Handy/pull/1767
[handy1827]: https://github.com/cjpais/Handy/issues/1827
[handy1925]: https://github.com/cjpais/Handy/issues/1925
[handy1904]: https://github.com/cjpais/Handy/issues/1904
[handy2164]: https://github.com/cjpais/Handy/issues/2164
[handy502]: https://github.com/cjpais/Handy/issues/502
[hex-ent]: https://github.com/kitlangton/Hex/blob/3e300721b8784ea19ede0359d8fbcca94cfb6a04/Hex/Hex.entitlements
[hex-fn]: https://github.com/kitlangton/Hex/blob/3e300721b8784ea19ede0359d8fbcca94cfb6a04/Hex/Clients/KeyEventMonitorClient.swift#L573
[hex-pass]: https://github.com/kitlangton/Hex/blob/3e300721b8784ea19ede0359d8fbcca94cfb6a04/Hex/Features/Transcription/TranscriptionFeature.swift#L194-L199
[hex-paste]: https://github.com/kitlangton/Hex/blob/3e300721b8784ea19ede0359d8fbcca94cfb6a04/Hex/Clients/PasteboardClient.swift#L302-L319
[hex-semantics]: https://github.com/kitlangton/Hex/blob/3e300721b8784ea19ede0359d8fbcca94cfb6a04/docs/hotkey-semantics.md
[hex-sleep]: https://github.com/kitlangton/Hex/blob/3e300721b8784ea19ede0359d8fbcca94cfb6a04/Hex/Clients/KeyEventMonitorClient.swift#L394
[hex-tap]: https://github.com/kitlangton/Hex/blob/3e300721b8784ea19ede0359d8fbcca94cfb6a04/Hex/Clients/KeyEventMonitorClient.swift#L424-L427
[hex2565]: https://github.com/anomalyco/hex/pull/2565
[hex4233]: https://github.com/anomalyco/hex/issues/4233
[hexrust-ent]: https://github.com/anomalyco/hex/blob/c072a864c637d33f7b8cf59216193f51025fd98e/.github/release/hex.entitlements
[hexrust-target]: https://github.com/anomalyco/hex/blob/c072a864c637d33f7b8cf59216193f51025fd98e/src/accessibility/paste_target.rs#L1-L8
[hexswift171]: https://github.com/kitlangton/Hex/issues/171
[hexswift184]: https://github.com/kitlangton/Hex/issues/184
[hk-block]: https://github.com/handy-computer/handy-keys/blob/ac7ffc34a5b69a829634328e48dbde9aa127b593/src/platform/macos/listener.rs#L607-L616
[hk-tap]: https://github.com/handy-computer/handy-keys/blob/ac7ffc34a5b69a829634328e48dbde9aa127b593/src/platform/macos/listener.rs#L744-L752
[jot]: https://github.com/google-gemini/jot-gemini-transcribe-macOS/blob/8f2d7a44d533dedc432351caa41227e65b0a4cec/JotCore/Sources/HotkeyEngine/FnUsageAdvisor.swift#L20-L23
[kalam]: https://github.com/singhkays/Kalam/pull/108
[kbd]: https://support.apple.com/guide/mac-help/keyboard-settings-kbdm162/mac
[ks]: https://github.com/sindresorhus/KeyboardShortcuts/blob/772133d9dbe800fdac0473226822994c5c162c58/Sources/KeyboardShortcuts/Shortcut.swift#L121-L143
[ks176]: https://github.com/sindresorhus/KeyboardShortcuts/issues/176#issuecomment-2434697928
[macwhisper]: https://docs.macwhisper.com/article/62-dictation-on-macos-273-allowing-macwhisper-in-system-app-protection-override
[moonlight]: https://github.com/joaaosc/Moonlight/blob/f4e83be5491340597fd33ea2d9fd0f5df184f479/docs/SANDBOX-FEASIBILITY.md
[news]: https://developer.apple.com/news/?id=oqng0zjk
[noodle]: https://github.com/pdparchitect/noodle/blob/469d9df61924c07c2455bfac199b40cbf4d77420/Support/Noodle-Release.entitlements
[ow-globe]: https://github.com/OpenWhispr/openwhispr/blob/9e05c671be42144354bd5ad007797147d33b1a83/resources/macos-globe-listener.swift#L57-L63
[ow726]: https://github.com/OpenWhispr/openwhispr/issues/726
[rn273]: https://developer.apple.com/documentation/macos-release-notes/macos-27_3-release-notes
[s148830]: https://support.apple.com/en-us/148830
[s149699]: https://support.apple.com/en-us/149699
[sandbox]: https://developer.apple.com/documentation/security/protecting-user-data-with-app-sandbox
[scroll]: https://github.com/brzzdev/SimpleScroll/blob/1e18ff2db87c685f1cdfe57c3496887e3239cdc8/docs/research/signing-and-permissions.md
[securefield]: https://developer.apple.com/documentation/applicationservices/kaxsecuretextfieldsubrole
[shot]: https://github.com/brzzdev/SimpleShot/blob/32fd508425f797efc5079286cf9ac8d08c5db8e7/docs/research/app-sandbox.md
[stella]: https://github.com/stella/stella/pull/11455
[tinkle]: https://github.com/pqrs-org/Tinkle/blob/97eab73279fcda6cad62baedda94faa5e838f558/src/Tinkle/Tinkle.entitlements
[tn3127]: https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements
[tw-readme]: https://github.com/TypeWhisper/typewhisper-mac/blob/17f07ae85224f319239b0eac54a0cf2f68fff439/docs/appstore/README.md?plain=1#L312
[tw2054]: https://github.com/TypeWhisper/typewhisper-mac/issues/2054
[tw2056]: https://github.com/TypeWhisper/typewhisper-mac/pull/2056
[tw2287]: https://github.com/TypeWhisper/typewhisper-mac/pull/2287
[tw2323]: https://github.com/TypeWhisper/typewhisper-mac/pull/2323
[vi1089]: https://github.com/Beingpax/VoiceInk/issues/1089
[wwdc]: https://developer.apple.com/videos/play/wwdc2019/701/
