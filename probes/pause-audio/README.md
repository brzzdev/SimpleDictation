# Pause probe

Throwaway code behind [Test pausing other audio in a sandboxed app](https://github.com/brzzdev/SimpleDictation/issues/18). The answer is on that issue.

- `IDENTITY=<hash> ./build.sh` builds the sandboxed probe, an unsandboxed one, and two silent fake players.
- `probe.sh <log> <command…>` runs the probe as its own app, so macOS asks it for permission.
- `trial.sh` sends commands by name while recording every app's level, and `timing.sh` measures the time to silence. Both were run in a macOS 27.3 VM with BlackHole as the output.
- `media/make.py` generates the tones and pages.
- `shots/system-audio-prompt.png` is the System Audio Recording prompt.
