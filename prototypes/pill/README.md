# Pill prototype

Throwaway code for [Prototype the Pill](https://github.com/brzzdev/SimpleDictation/issues/15). Never merge it.

**Chosen:** B, with the glass capsule under the menu bar on screens without a notch, and no live text. The [ticket](https://github.com/brzzdev/SimpleDictation/issues/15) has the full design, which goes further than this code.

Driven by the real microphone and Parakeet Unified. `pill-states.png` shows every state.

- **A, Capsule:** a glass capsule near the bottom of the screen.
- **B, Notch:** the notch grows. Without one, B is either a black tab on the top edge or a glass capsule under the menu bar.
- **C, Corner:** a glass card under the menu bar, on the right. Dropped after the first round, and kept in `dropped/`, which isn't built.

```sh
./build.sh run
```

The first build downloads the 731 MB model into `.model/`. Hold ⌃⌥D or press ⌃⌥T to talk, and press ⌃⌥1 to ⌃⌥4 to change the Pill. A Pill this Mac's screen can't show appears on a drawing of one that can. The control panel holds any state still, and simulates slow, copied, failed, and microphone-off results. "Inserted" only shows the Transcript in the panel. "Copied" really does use the clipboard.

`PillLab --bench clip.wav` times the live text settings on a 16 kHz mono file, and `--pretend clip.wav` uses that file in place of the microphone.
