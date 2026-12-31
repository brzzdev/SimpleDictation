# Speech models for British English on a Mac

Research for [issue 3](https://github.com/brzzdev/SimpleDictation/issues/3), checked on 31 December 2026. No model was downloaded or run, so nothing here says how a model does on the owner's voice.

**Inferred** marks a conclusion drawn from the sources. **Unconfirmed** marks something no source settled.

## Answer

Benchmark these five. The first four run through one library, transcribe.cpp 0.6.0, and the fifth is built into macOS.

| | Model | File or API | Why it is here |
| --- | --- | --- | --- |
| 1 | Cohere Transcribe 2.0 | `cohere-transcribe-2.0-Q8_0.gguf` | Most accurate open model on the leaderboard that is practical on a Mac. It is also what Handy runs for the owner, so it is the one to match. |
| 2 | Qwen3-ASR 1.7B | `Qwen3-ASR-1.7B-Q8_0.gguf` | Close to Cohere on native accents, and it accepts a word list and context text. |
| 3 | Cohere Transcribe 2.0 Nano | `cohere-transcribe-2.0-nano-Q8_0.gguf` | A quarter of the download and nearly three times as fast as the full model on an M1. |
| 4 | Parakeet Unified EN 0.6B | `parakeet-unified-en-0.6b-Q8_0.gguf` | Live text from the same file, a word list for the final pass, and the fastest measured of the five. |
| 5 | Apple Speech, `en_GB` | `DictationTranscriber` and `SpeechTranscriber` in macOS 27.3 | The only one with a British locale. Nothing to ship or host, live text, and no third-party licence. |

Three findings matter more than the ranking:

- **No model here promises British spelling.** Only Apple's takes a British locale. Plan for a spelling step after the model whichever one wins.
- **The most accurate model takes no word list and gives no live text.** If Cohere 2.0 wins, the Vocabulary has to be applied to its text afterwards, and the Pill shows no words while recording.
- **Published error rates ignore spelling.** The leaderboard turns British spellings into American ones before scoring, so its figures say nothing about British output, and its scorer must not be used unchanged for our benchmark.

## Published accuracy

These are word error rates from the [Open ASR Leaderboard](https://huggingface.co/spaces/hf-audio/open_asr_leaderboard) v1.23.0 of 31 December 2026 ([source revision](https://huggingface.co/spaces/hf-audio/open_asr_leaderboard/tree/565b33f1ee148e9625331fb48c5088ec7c1e223e)). Lower is better. The figures were read from the live tables, because the results files behind them are not public.

- **Average** covers nine English sets.
- **Scripted** is read speech from private sets, the nearest thing to dictation.
- **Native accents** is the "Inner Circle" average over private US, UK, Australian, and Canadian sets.

| Model | Average | Scripted | Native accents |
| --- | ---: | ---: | ---: |
| Cohere Transcribe 2.0 | 4.97 | 2.38 | 7.07 |
| TheWhisper large-v3-turbo | 5.65 | 3.79 | 7.85 |
| Cohere Transcribe 2.0 Nano | 5.77 | 3.10 | 7.44 |
| Qwen3-ASR 1.7B | 6.15 | 2.87 | 7.11 |
| Parakeet Ultra | 6.56 | 3.62 | 7.86 |
| Parakeet TDT 0.6B v3 | 7.04 | 4.27 | 8.20 |
| Whisper large-v3 | 8.24 | 3.60 | 8.73 |
| Whisper large-v3-turbo | 8.75 | 4.06 | 8.89 |

The private data includes two British sets, 2.43 hours read and 5.96 hours conversational ([dataset list](https://huggingface.co/spaces/hf-audio/open_asr_leaderboard/blob/565b33f1ee148e9625331fb48c5088ec7c1e223e/constants.py#L113-L125)). The leaderboard publishes no separate British score, saying that it aggregates so that no single split is exposed ([same file](https://huggingface.co/spaces/hf-audio/open_asr_leaderboard/blob/565b33f1ee148e9625331fb48c5088ec7c1e223e/constants.py)).

Two of the shortlist are not on it:

- **Parakeet Unified EN.** NVIDIA reports 5.91 offline on the leaderboard's older public sets, against 6.04 for Parakeet TDT v2 ([model card](https://huggingface.co/nvidia/parakeet-unified-en-0.6b/blob/fe53cd885760c96b6a5f51a0bfd362cb4584a98b/README.md)). That is not comparable with the table above. NVIDIA describes most of its training speech as US English (same card).
- **Apple.** I found no accuracy figure from Apple. The best first-hand test found is from Argmax, which sells a competing product: 14.0 for `SpeechTranscriber` against 12.8 for Whisper small.en on 12 hours of earnings calls, on the first macOS 26 beta in June 2025 ([Argmax](https://www.argmaxinc.com/blog/apple-and-argmax)). It predates macOS 27.

One set scores four of the shortlist the same way, in the format we would ship. On FLEURS English at Q8_0, transcribe.cpp measured Qwen3-ASR at 3.23, Cohere 2.0 at 3.27, Parakeet Unified at 3.99, and Cohere Nano at 4.05 ([`catalog.db` in release 0.6.0](https://github.com/handy-computer/transcribe.cpp/releases/tag/v0.6.0)). The first two are too close to separate: their 95% ranges are 2.85 to 3.65 and 2.88 to 3.67.

### Why spelling is invisible in these numbers

The leaderboard's English scorer maps British spellings to American ones, `colour` to `color` for example, and removes fillers such as "um" ([normaliser](https://github.com/huggingface/open_asr_leaderboard/blob/391716bb03233d90fb13553f8f2628a336ea189a/normalizer/normalizer.py#L623-L812), [spelling list](https://github.com/huggingface/open_asr_leaderboard/blob/391716bb03233d90fb13553f8f2628a336ea189a/normalizer/english_abbreviations.py)). A model that wrote American spelling throughout would lose nothing.

## Size, memory, and speed

Times are for a finished recording on the GPU, after the model has loaded. The clips are 11 and 35 seconds long. Except where noted they come from transcribe.cpp's own measurements on an M4 Max, in the [0.6.0 catalogue](https://github.com/handy-computer/transcribe.cpp/releases/tag/v0.6.0).

| Model at Q8_0 | Download | 11 s clip | 35 s clip | Load |
| --- | ---: | ---: | ---: | ---: |
| Cohere 2.0 | 2.35 GB | 0.63 s on an **M1** | 2.21 s on an **M1** | not published |
| Cohere 2.0 Nano | 528 MB | 0.22 s on an **M1** | 0.83 s on an **M1** | not published |
| Qwen3-ASR 1.7B | 2.19 GB | 0.25 s | 0.98 s | about 0.6 s |
| Parakeet Unified EN | 731 MB | 0.06 s | 0.16 s | about 0.2 s |
| Apple Speech | none in the app | not published | not published | not published |

- **Cohere 2.0 has no published M4 Max time.** Its port was timed on an M1 instead ([2.0](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/docs/models/cohere-transcribe-2.0.md#performance), [Nano](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/docs/models/cohere-transcribe-2.0-nano.md)). The previous Cohere model, also about 2B parameters, took 0.15 s and 0.48 s on the M4 Max. **Inferred:** 2.0 should land near that, inside the one-second target for a 35-second Dictation.
- **Qwen3-ASR is the one at risk on delay.** It uses almost the whole second on 35 seconds of speech. **Inferred:** a minute-long Dictation would miss the target.
- **Memory.** On Metal the weights are mapped from the file, so macOS can reclaim them and they do not count towards the app's footprint ([Swift binding](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/bindings/swift/README.md#backends)). Both Cohere models measured 90 to 290 MB of process memory that way. Reading the weights still needs roughly the file size: Cohere 2.0 used 2.5 GB of graphics memory on a Vulkan machine ([memory table](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/docs/models/cohere-v2.md#memory)). I found no figures for Qwen3-ASR or Parakeet.
- **Apple** adds nothing to the app's download or memory, by Argmax's account ([Argmax](https://www.argmaxinc.com/blog/apple-and-argmax)). The system downloads, updates, and shares the assets ([AssetInventory](https://developer.apple.com/documentation/speech/assetinventory)).

## Live text, word lists, and British spelling

| Model | Live text | Word list | Steering to British |
| --- | --- | --- | --- |
| Cohere 2.0 and Nano | No | No | No control |
| Qwen3-ASR 1.7B | Not in transcribe.cpp | Yes | Context text might help. Untested. |
| Parakeet Unified EN | Yes | Yes, final pass only | No control |
| Apple `DictationTranscriber` | Yes | Yes, up to 100 phrases | `en_GB` locale |
| Apple `SpeechTranscriber` | Yes | Not documented | `en_GB` locale |

**Cohere.** The card says there is no native streaming, and that free-form prompts and custom vocabulary lists are not supported. The only controls are language, which is plain `en`, and verbatim or clean transcripts ([model card](https://huggingface.co/CohereLabs/cohere-transcribe-2.0/blob/e7a14c47621a0b2f905fe22e42f601ac0e218201/README.md)). Clean mode drops fillers and repeated words, and Cohere says it suits dictation. That could cover the map's filler-word rule. A code search found no use of it in Handy, so the benchmark should try both modes.

**Qwen3-ASR.** Its report says the model uses text in the system prompt as background knowledge, and was deliberately trained not to follow instructions there ([report, arXiv 2601.21337](https://arxiv.org/abs/2601.21337)). transcribe.cpp exposes this as a vocabulary and a context prompt ([prompting](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/docs/prompting.md)). **Inferred:** telling it to "use British spelling" should do nothing, but a sentence written in British spelling might tilt it. Handy guards against this kind of model returning the word list itself as the transcript ([source](https://github.com/cjpais/Handy/blob/v0.10.3/src-tauri/src/managers/transcription.rs#L1628)), and we would need the same guard.

**Parakeet Unified.** The same file does live and finished transcription. transcribe.cpp boosts Vocabulary terms while decoding a finished recording, but ignores them while streaming ([prompting](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/docs/prompting.md#parakeet-vocabulary)). Live text runs 0.16 to 2.08 s behind speech, and accuracy falls as the delay shrinks ([streaming](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/docs/models/parakeet-unified-en-0.6b.md#streaming)). **Inferred:** show live text in the Pill, then transcribe the whole recording again for the result. At 0.16 s for 35 seconds, the second pass is cheap.

**Apple.** Both transcribers offered `en_GB` when queried on macOS 27.3.1. Apple documents contextual phrases for `DictationTranscriber`, advising one or two words each and no more than 100 in total ([contextualStrings](https://developer.apple.com/documentation/speech/analysiscontext/contextualstrings)). It documents nothing similar for `SpeechTranscriber`. `DictationTranscriber` uses the same models as system dictation ([docs](https://developer.apple.com/documentation/speech/dictationtranscriber)), so run both. **Unconfirmed:** that `en_GB` always gives British spelling. Apple does not say so.

## Running each from a sandboxed Swift app

### transcribe.cpp 0.6.0, for models 1 to 4

- **Licence:** MIT, with MIT parts inside ([third-party list](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/THIRD-PARTY-LICENSES.md)). Handy 0.10.3 runs every model through this version ([Cargo.toml](https://github.com/cjpais/Handy/blob/v0.10.3/src-tauri/Cargo.toml)).
- **Swift:** a first-party wrapper covers models, sessions, live text, cancellation, and vocabulary. Its package is not published yet, and its README still says "in development" ([README](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/bindings/swift/README.md)). Until it is, copy the wrapper's source in with its notice and use the released binary: `TranscribeCpp.xcframework.zip`, 12 MB, SHA-256 `f28118bb9223a5165319fff039af5ba0c8d645b55840ea9644c7d9ca88363ccd`.
- **Sandbox: expected to work, unconfirmed.** It is an in-process dynamic framework with its Metal code embedded ([build script](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/scripts/ci/build_xcframework.sh)). **Inferred:** it needs no entitlement of its own, only a model file the app can read, and it must be signed with the app. I found no statement or sandboxed example from the project, and Handy itself is not sandboxed ([entitlements](https://github.com/cjpais/Handy/blob/v0.10.3/src-tauri/Entitlements.plist)). Downloading a model needs `com.apple.security.network.client`.

### Apple Speech, for model 5

- **Licence:** part of macOS.
- **Sandbox: expected to work, unconfirmed.** It is a system framework. Apple says these transcribers do not send audio to its servers, and that the speech recognition permission is for `SFSpeechRecognizer` only ([docs](https://developer.apple.com/documentation/speech/asking-permission-to-use-speech-recognition)). The microphone permission still applies.
- **Risk:** Apple can change the model in a system update, so its results can move without an app update.

### Core ML alternatives

[FluidAudio 0.18.8](https://github.com/FluidInference/FluidAudio/tree/v0.18.8) (Apache-2.0) is a proper Swift package and runs Parakeet Unified, Parakeet Ultra, and both Cohere 2.0 models on the Neural Engine. It has the better sandbox evidence: the sandboxed Swift version of Hex used it ([entitlements](https://github.com/kitlangton/Hex/blob/v0.8.5/Hex/Hex.entitlements)).

It is a poor fit for the full Cohere model. That build is 3.7 GB, still marked beta, and took 1.70 s for a 23.7-second clip on an M5 Pro ([docs](https://github.com/FluidInference/FluidAudio/blob/v0.18.8/Documentation/ASR/Cohere.md)). The same page gives Nano 0.37 to 0.48 s for a similar clip. If Nano or Parakeet wins, FluidAudio is worth comparing before choosing the library.

[WhisperKit 1.2.0](https://github.com/argmaxinc/argmax-oss-swift/tree/v1.2.0) (MIT) runs Whisper only, and its example app is sandboxed ([entitlements](https://github.com/argmaxinc/argmax-oss-swift/blob/v1.2.0/Examples/WhisperAX/WhisperAX/Resources/WhisperAX.entitlements)).

### Model licences

| Model | Licence | What it asks |
| --- | --- | --- |
| Cohere 2.0 and Nano | [Apache-2.0](https://huggingface.co/CohereLabs/cohere-transcribe-2.0/blob/e7a14c47621a0b2f905fe22e42f601ac0e218201/README.md) | Keep the licence and notices |
| Qwen3-ASR 1.7B | [Apache-2.0](https://huggingface.co/Qwen/Qwen3-ASR-1.7B/blob/7278e1e70fe206f11671096ffdd38061171dd6e5/README.md) | Keep the licence and notices |
| Parakeet Unified EN | [NVIDIA Open Model License](https://www.nvidia.com/en-us/agreements/enterprise-software/nvidia-open-model-license/) | Allows commercial use and redistribution. Pass on the agreement and a notice file. Also has indemnity and termination terms. |

**Inferred, not legal advice:** MIT and Apache-2.0 code can go in a GPL-3.0-or-later app. NVIDIA's extra terms make its weights better as a separate download than as part of the app.

## How to run each on a recorded file

The input must be 16 kHz mono WAV for transcribe.cpp:

```sh
ffmpeg -i recording.m4a -ar 16000 -ac 1 passage.wav
```

Build the command-line tool once. The release's ready-made macOS archive holds libraries only.

```sh
git clone --branch v0.6.0 https://github.com/handy-computer/transcribe.cpp
cd transcribe.cpp
cmake -B build && cmake --build build
```

Download the exact files:

```sh
hf download handy-computer/cohere-transcribe-2.0-gguf cohere-transcribe-2.0-Q8_0.gguf \
  --revision c5ee570b152bafdede71a08da15a10526d889209 --local-dir models
hf download handy-computer/Qwen3-ASR-1.7B-gguf Qwen3-ASR-1.7B-Q8_0.gguf \
  --revision 0e0a596e3959c3f3f2ab7d443a5b6f0f4a4bba6f --local-dir models
hf download handy-computer/cohere-transcribe-2.0-nano-gguf cohere-transcribe-2.0-nano-Q8_0.gguf \
  --revision e964315c3683c5c767418452ccce0819f455ac11 --local-dir models
hf download handy-computer/parakeet-unified-en-0.6b-gguf parakeet-unified-en-0.6b-Q8_0.gguf \
  --revision 843b1b175ace04f5a89d379c79e2518c0d065b25 --local-dir models
```

Run them. `terms.txt` holds one Vocabulary term per line.

```sh
cli=build/bin/transcribe-cli

$cli -m models/cohere-transcribe-2.0-Q8_0.gguf -l en --timestamps none --style verbatim passage.wav
$cli -m models/cohere-transcribe-2.0-Q8_0.gguf -l en --timestamps none --style clean passage.wav
$cli -m models/cohere-transcribe-2.0-nano-Q8_0.gguf -l en --timestamps none --style clean passage.wav
$cli -m models/Qwen3-ASR-1.7B-Q8_0.gguf -l en --vocabulary-file terms.txt passage.wav
$cli -m models/parakeet-unified-en-0.6b-Q8_0.gguf --vocabulary-file terms.txt passage.wav

# Live text, about 1.1 s behind speech
$cli -m models/parakeet-unified-en-0.6b-Q8_0.gguf --stream-chunk-ms 560 \
  --stream-buf-left-ms 5600 --stream-buf-chunk-ms 560 --stream-buf-right-ms 560 passage.wav
```

The flags were checked against the [0.6.0 source](https://github.com/handy-computer/transcribe.cpp/blob/v0.6.0/examples/cli/main.cpp), but not run.

For Apple, save this as `main.swift`, build it with `swiftc main.swift -o apple-speech`, and run `./apple-speech passage.wav DeepL …`. It type-checks against the macOS 27.3 SDK but was not run.

```swift
import AVFoundation
import Speech

let file = try AVAudioFile(forReading: URL(filePath: CommandLine.arguments[1]))
let locale = Locale(identifier: "en_GB")
let transcriber = DictationTranscriber(locale: locale, preset: .longDictation)
if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
  try await request.downloadAndInstall()
}
let context = AnalysisContext()
context.contextualStrings[.general] = Array(CommandLine.arguments.dropFirst(2))
let transcript = Task {
  try await transcriber.results.reduce(into: "") { $0 += String($1.text.characters) }
}
let analyzer = SpeechAnalyzer(modules: [transcriber])
try await analyzer.setContext(context)
try await analyzer.start(inputAudioFile: file, finishAfterFile: true)
print(try await transcript.value)
```

For the second Apple run, change the transcriber to `SpeechTranscriber(locale: locale, preset: .transcription)`.

## Considered and left out

- **AISpeech ASR Pro 1212 (4.70), Odesa-1 Pro (4.96), and Ishiki ASR 1.0 (5.02).** The leaderboard marks all three as ensembles. AISpeech's combines eight models and peaked at 59 GiB of GPU memory ([card](https://huggingface.co/AISpeech/aispeech-ASR-pro-1212-hf/blob/e4e9de5365f2aca13bab5e7f2efc0293d59c65a6/README.md)). Odesa-1 Pro is 141 GB and non-commercial, and Ishiki is 26.6 GB.
- **Milk Labs One Percent (4.98).** Cohere 2.0 made smaller, with a slower decoder. It is written for NVIDIA GPUs ([card](https://huggingface.co/milk-labs/one-percent_cohere-transcribe-2.0/blob/620dfb3e3f2949f1023caf2d78eccbcada0c29f1/README.md)).
- **AISpeech ASR 1206 (5.30) and Odesa-1 Mini (5.53).** Both use the Qwen3-ASR design, are Apache-2.0, and beat the original's 6.15. AISpeech 1206 also scores 6.97 on native accents, ahead of Cohere's 7.07. I found no transcribe.cpp build of either. If Qwen3-ASR does well, converting one is the obvious next test, after checking that it still uses the word list.
- **TheWhisper large-v3-turbo (5.65).** The strongest Whisper descendant, and first reserve. Whisper can be nudged towards spellings by a prompt, though OpenAI calls that "not especially reliable" ([guide](https://developers.openai.com/cookbook/examples/whisper_prompting_guide)). It does worse than all three leaderboard models on the shortlist for read speech and native accents, and the maker's Apple SDK needs an account token ([card](https://huggingface.co/TheStageAI/thewhisper-large-v3-turbo/blob/6990767a4b1c15bd7d3a77ba6953236bc8acdb1d/README.md)). The transcribe.cpp build I found is one person's [4-bit conversion](https://huggingface.co/suatkocar/thewhisper-large-v3-turbo-GGUF/tree/971c5e42b20235a8320f48c34486361da1bb08ba).
- **Whisper large-v3 (8.24) and turbo (8.75).** Behind on accuracy. Large-v3 also took 1.79 s for 35 seconds on the M4 Max.
- **Parakeet Ultra (6.56).** More accurate than TDT v3 and close to Unified on speed, but with no live text. Unified did slightly better on FLEURS English, 3.99 against 4.26 in transcribe.cpp's catalogue. Swap it in if live text stops mattering.
- **TranscribePsy2 0.6B (5.88).** A better-scoring, Apache-2.0 retraining of Parakeet v3. Its published files are for its maker's own engine, not transcribe.cpp ([card](https://huggingface.co/qvac/TranscribePsy2-0.6B-ggufs/blob/73eabe20227ab95d3bc4610331e62758df8614a0/README.md)).
- **Nemotron 3.5 Transcribe 30B (6.13).** Larger than Cohere and less accurate.

## What this changes for other tickets

- **[Benchmark the speech models](https://github.com/brzzdev/SimpleDictation/issues/8):** score spelling, fillers, numbers, and names against the exact text, and do not use the leaderboard's normaliser. Time Cohere on the owner's Mac, since nobody has published that. Run Cohere in both styles, Qwen3-ASR and Parakeet with and without the word list, and both Apple transcribers. Include a Dictation of about a minute, because that is where Qwen3-ASR may miss the target.
- **[Choose the speech model](https://github.com/brzzdev/SimpleDictation/issues/9):** Cohere means no live text. At 2.35 GB it, like Qwen3-ASR, suits a first-run download better than shipping in the app (**inferred**). Prove transcribe.cpp in a sandboxed app before settling on it.
- **[Find out what could do Clean-Up](https://github.com/brzzdev/SimpleDictation/issues/6) and [Decide whether v1 needs Clean-Up](https://github.com/brzzdev/SimpleDictation/issues/11):** Cohere's clean mode may already remove fillers, so measure it first.
- **[Decide how spelling, Vocabulary, and spoken formatting work](https://github.com/brzzdev/SimpleDictation/issues/12):** assume a British spelling step after the model. If Cohere wins, the Vocabulary needs its own step too. Handy does this with fuzzy and sound-alike matching, in MIT-licensed code we can borrow ([source](https://github.com/cjpais/Handy/blob/v0.10.3/src-tauri/src/audio_toolkit/text.rs#L136-L151)).
- **[Decide shortcuts, permissions, and the sandbox](https://github.com/brzzdev/SimpleDictation/issues/13):** nothing found here rules the sandbox out. A model download needs the outgoing network entitlement.
- **[Prototype the Pill](https://github.com/brzzdev/SimpleDictation/issues/15):** design it to work without live text.

## Still unknown

- How any of these does on the owner's voice, and which spellings each one writes.
- Cohere 2.0's speed, load time, and memory on an M4 Max.
- Whether transcribe.cpp runs in the App Sandbox. A small signed test app would settle it.
- Apple's accuracy and speed on macOS 27, and whether `en_GB` spells consistently.
- Whether British context text changes Qwen3-ASR's spelling.
- How well any of these handles "new line", "new paragraph", and "bullet point". No source covers it.
